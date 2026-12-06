import Foundation
import Security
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
    /// Result of an update the user started with the button, shown as an alert.
    @Published var notice: String?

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

    /// Downloads the newest data. `manual` is true when the user pressed the update button or pulled to refresh.
    func refresh(manual: Bool = false) async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        let before = data?.updated
        do {
            async let r = fetch("resorts.json")
            async let d = fetch("data.json")
            let (rd, dd) = try await (r, d)
            if apply(resortsData: rd, dataData: dd) {
                try? rd.write(to: cacheDir.appendingPathComponent("resorts.json"))
                try? dd.write(to: cacheDir.appendingPathComponent("data.json"))
                message = nil
                if manual, let now = data?.updated, let before, now <= before {
                    notice = "This is already the newest data (from \(Day.stamp(now))). New data is published at 06:07, 11:07 and 17:07."
                }
            } else {
                message = "The downloaded data could not be read."
                if manual { notice = message }
            }
        } catch let e as FetchError {
            message = e.text + (data.map { " Showing the data from \(Day.stamp($0.updated))." } ?? "")
            if manual { notice = message }
        } catch {
            message = "No connection. " + (data.map { "Showing the data from \(Day.stamp($0.updated))." } ?? "Try again later.")
            if manual { notice = message }
        }
    }

    struct FetchError: Error {
        let status: Int
        var text: String {
            switch status {
            case 404: return "Could not find the data on GitHub (404). If the repository is private, add a GitHub token under Info → Data access."
            case 401, 403: return "GitHub refused the download (\(status)). Check the GitHub token under Info → Data access."
            default: return "GitHub answered with error \(status)."
            }
        }
    }

    /// Optional read-only GitHub token, needed only when the repository is private. Kept in the Keychain.
    var githubToken: String {
        get { Keychain.read("github-token") ?? "" }
        set { objectWillChange.send(); Keychain.write("github-token", newValue.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    private func fetch(_ name: String) async throws -> Data {
        let token = githubToken
        var req: URLRequest
        if token.isEmpty {
            // public raw file; the time parameter skips GitHub's 5-minute CDN cache
            var c = URLComponents(url: Store.base.appendingPathComponent(name), resolvingAgainstBaseURL: false)!
            c.queryItems = [URLQueryItem(name: "t", value: String(Int(Date().timeIntervalSince1970)))]
            req = URLRequest(url: c.url!)
        } else {
            // GitHub API: works for private repositories with a token
            req = URLRequest(url: URL(string: "https://api.github.com/repos/Chris-O77/iOS-app-Snow/contents/data/\(name)?ref=main")!)
            req.setValue("application/vnd.github.raw+json", forHTTPHeaderField: "Accept")
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        }
        req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        req.timeoutInterval = 20
        let (d, resp) = try await URLSession.shared.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw FetchError(status: code) }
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

/// Minimal Keychain wrapper for one string value per key.
enum Keychain {
    private static func query(_ key: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "PowderHQ", kSecAttrAccount as String: key]
    }
    static func read(_ key: String) -> String? {
        var q = query(key)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func write(_ key: String, _ value: String) {
        SecItemDelete(query(key) as CFDictionary)
        guard !value.isEmpty else { return }
        var q = query(key)
        q[kSecValueData as String] = Data(value.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(q as CFDictionary, nil)
    }
}
