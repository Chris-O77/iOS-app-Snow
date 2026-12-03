import Foundation
import SwiftUI

/// Loads the published data from GitHub, keeps an offline copy, and holds the user's favourites, filters and home.
@MainActor
final class Store: ObservableObject {
    static let base = URL(string: "https://raw.githubusercontent.com/Chris-O77/iOS-app-Snow/main/data/")!

    @Published private(set) var resorts: [Resort] = []
    @Published private(set) var data: DataSet?
    @Published private(set) var derived: [String: Derived] = [:]
    @Published private(set) var loading = false
    @Published private(set) var message: String?

    // filters (shared by all tabs)
    @Published var minKm: Double = 0
    @Published var openOnly = false
    @Published var halfOpen = false
    @Published var trainOnly = false
    @Published var favouritesOnly = false

    @Published var favourites: Set<String> = [] { didSet { UserDefaults.standard.set(Array(favourites), forKey: "favourites") } }
    @Published var home: Home = .noordwijk { didSet { saveHome() } }

    init() {
        favourites = Set(UserDefaults.standard.stringArray(forKey: "favourites") ?? [])
        if let h = UserDefaults.standard.dictionary(forKey: "home"), let n = h["name"] as? String,
           let la = h["lat"] as? Double, let lo = h["lon"] as? Double { home = Home(name: n, lat: la, lon: lo) }
        loadCache()
    }

    // MARK: loading

    private var cacheDir: URL { FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0] }

    private func loadCache() {
        guard let r = try? Data(contentsOf: cacheDir.appendingPathComponent("resorts.json")),
              let d = try? Data(contentsOf: cacheDir.appendingPathComponent("data.json")) else { return }
        apply(resortsData: r, dataData: d)
    }

    func refresh() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            async let r = fetch("resorts.json")
            async let d = fetch("data.json")
            let (rd, dd) = try await (r, d)
            if apply(resortsData: rd, dataData: dd) {
                try? rd.write(to: cacheDir.appendingPathComponent("resorts.json"))
                try? dd.write(to: cacheDir.appendingPathComponent("data.json"))
                message = nil
            } else {
                message = "The downloaded data could not be read."
            }
        } catch {
            message = data == nil ? "No connection. Pull down to try again." : "Offline: showing the data from \(Day.stamp(data!.updated))."
        }
    }

    private func fetch(_ name: String) async throws -> Data {
        var req = URLRequest(url: Store.base.appendingPathComponent(name))
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.timeoutInterval = 20
        let (d, resp) = try await URLSession.shared.data(for: req)
        guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return d
    }

    @discardableResult
    private func apply(resortsData: Data, dataData: Data) -> Bool {
        guard let ra = (try? JSONSerialization.jsonObject(with: resortsData)) as? [Any],
              let dobj = (try? JSONSerialization.jsonObject(with: dataData)) as? JObj,
              let ds = DataSet(dobj) else { return false }
        let rs = ra.compactMap { ($0 as? JObj).flatMap(Resort.init) }
        let dv = Score.deriveAll(rs, ds)
        resorts = rs.filter { dv[$0.id] != nil }
        data = ds
        derived = dv
        return true
    }

    // MARK: helpers for views

    func resort(_ id: String) -> Resort? { resorts.first { $0.id == id } }
    func area(_ id: String) -> AreaData? { data?.areas[id] }
    var days: [String] { data?.days ?? [] }

    func passes(_ r: Resort) -> Bool {
        guard let v = derived[r.id] else { return false }
        if v.kt < minKm { return false }
        if openOnly && !v.open { return false }
        if halfOpen && v.liftShare < 0.5 { return false }
        if trainOnly && !r.trainDirect { return false }
        if favouritesOnly && !favourites.contains(r.id) { return false }
        return true
    }
    var filtered: [Resort] { resorts.filter(passes) }
    var ranked: [Resort] { filtered.sorted { derived[$0.id]!.score > derived[$1.id]!.score } }
    var activeFilterCount: Int { [minKm > 0, openOnly, halfOpen, trainOnly, favouritesOnly].filter { $0 }.count }

    func toggleFavourite(_ id: String) { if favourites.contains(id) { favourites.remove(id) } else { favourites.insert(id) } }

    func travel(_ r: Resort) -> Travel { TravelCalc.travel(r, from: home) }

    /// Areas over the forecast powder threshold: 30 cm in 48 h or 60 cm in 7 days at the peak.
    var alertAreas: [Resort] {
        resorts.filter { r in derived[r.id].map { $0.s2 >= 30 || $0.s7 >= 60 } ?? false }
            .sorted { derived[$0.id]!.s7 > derived[$1.id]!.s7 }
    }
    var alertOn: Bool { (data?.wp.alert ?? false) || !alertAreas.isEmpty }

    private func saveHome() {
        UserDefaults.standard.set(["name": home.name, "lat": home.lat, "lon": home.lon], forKey: "home")
    }
}
