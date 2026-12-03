import Foundation

/// Derived numbers for one area. Same formulas as the web tool (score.js), so both show the same ranking.
struct Derived {
    var f3: [Double] = [0, 0, 0]            // 7-day snowfall valley / mid / peak (model)
    var s7 = 0.0, s2 = 0.0
    var sv: [Double?] = [nil, nil, nil]     // snow on the ground valley / mid / peak
    var svFromResort: [Bool] = [false, false, false]
    var depth = 0.0
    var past7: [Double?] = [nil, nil, nil]
    var wp: [Double?]?                      // wePowder 6-day top / mid / valley
    var wrec: [Double?]?                    // wePowder latest snowfall top / mid / valley
    var wwhen: String?
    var wdays = 99
    var gAvg = 0.0, gMax = 0.0, wAvg = 0.0
    var scMeteo = 0.0, scWp: Double?, scFall = 0.0, scBase = 0.0, scWind = 0.0, scRecent = 0.0
    var score = 0.0
    var fall = 0.0                          // headline 7-day snowfall at the peak (model + wePowder)
    var fallLevels: [Double] = [0, 0, 0]    // valley / mid / peak, blended with wePowder
    var ride: [Int] = [], fresh: [Int] = [], tags: [[Tag]] = []
    var best = 0, rideMax = 0
    var quality: String?
    var status: String?, open = false
    var lo = 0, lt = 0, ko = 0.0, kt = 0.0, liftSrc = "Magic Pass"
    var bfLifts: (Int, Int)?
    var rank = 0

    enum Tag: String, CaseIterable {
        case powder, storm, bluebird, wind, rain, thin
        var symbol: String {
            let m: [Tag: String] = [.powder: "snowflake", .storm: "cloud.snow", .bluebird: "sun.max", .wind: "wind", .rain: "cloud.rain", .thin: "exclamationmark.triangle"]
            return m[self] ?? "circle"
        }
        var label: String {
            let m: [Tag: String] = [.powder: "powder day", .storm: "storm riding", .bluebird: "bluebird", .wind: "wind-hold risk", .rain: "rain risk", .thin: "thin base"]
            return m[self] ?? rawValue
        }
    }

    var liftShare: Double { lt > 0 ? Double(lo) / Double(lt) : 0 }
}

enum Score {
    static func W(_ p: Double?, _ m: Double?) -> Double {
        if let p, let m { return 0.6 * p + 0.4 * m }
        return p ?? m ?? 0
    }

    static func rideWord(_ v: Int) -> String { v >= 75 ? "epic" : v >= 60 ? "great" : v >= 45 ? "good" : v >= 30 ? "fair" : "poor" }

    static func derive(_ r: Resort, _ x: AreaData) -> Derived? {
        guard let d = x.d else { return nil }
        var o = Derived()
        let sfP = x.sfLevels?[2] ?? d.sf, sfM = x.sfLevels?[1] ?? d.sf, sfV = x.sfLevels?[0] ?? d.sf
        o.f3 = [sum(sfV.prefix(7)), sum(sfM.prefix(7)), sum(sfP.prefix(7))]
        o.s7 = o.f3[2]
        o.s2 = (at(sfP, 0) ?? 0) + (at(sfP, 1) ?? 0)

        let bf = x.bf
        o.sv = [bf?.val ?? at(x.dep, 0), at(x.dep, 1), bf?.mtn ?? at(x.dep, 2)]
        o.svFromResort = [bf?.val != nil, false, bf?.mtn != nil]
        o.depth = o.sv[2] ?? o.sv[1] ?? 0
        if let p = x.past { o.past7 = p.map { sum($0) } }

        if let w = x.wpr, w.count >= 3 {
            o.wp = (0..<3).map { num(w[$0]) }
            if w.count >= 6 { o.wrec = (3..<6).map { num(w[$0]) } }
            if w.count >= 7, let when = str(w[6]) {
                o.wwhen = when
                if when.contains("vandaag") || when.contains("today") { o.wdays = 0 }
                else if when.contains("gisteren") || when.contains("yesterday") { o.wdays = 1 }
                else { o.wdays = Int(when.prefix { $0.isNumber }) ?? 99 }
            }
        }

        let wg7 = d.wg.prefix(7).compactMap { $0 }, ws7 = d.ws.prefix(7).compactMap { $0 }
        o.gAvg = wg7.isEmpty ? 0 : wg7.reduce(0, +) / Double(wg7.count)
        o.gMax = wg7.max() ?? 0
        o.wAvg = ws7.isEmpty ? 0 : ws7.reduce(0, +) / Double(ws7.count)

        o.scMeteo = W(o.f3[2], o.f3[1])
        o.scWp = o.wp.map { W($0[0], $0[1]) }
        o.scFall = o.scWp.map { 0.5 * o.scMeteo + 0.5 * $0 } ?? o.scMeteo
        o.scBase = W(o.sv[2], o.sv[1])
        o.scWind = 0.6 * max(0, o.gAvg - 50) + 0.5 * max(0, o.wAvg - 20)
        if let rec = o.wrec, o.wdays <= 3 { o.scRecent = W(rec[0], rec[1]) * (o.wdays <= 1 ? 1 : 0.5) }
        o.score = o.scFall + 0.3 * o.scBase + 0.5 * o.scRecent - o.scWind

        let wpPeak = o.wp?[0]
        o.fall = wpPeak.map { (o.f3[2] + $0) / 2 } ?? o.f3[2]
        o.fallLevels = (0..<3).map { k in
            let m = o.f3[k]
            if let q = o.wp?[2 - k] { return (m + q) / 2 }
            return m
        }

        // per-day ride score
        let nd = min(8, sfP.count)
        func blend(_ i: Int) -> Double {
            if i >= 0 { return W(at(sfP, i), at(sfM, i)) }
            guard let p = x.past else { return 0 }
            let k = p[2].count + i
            return k >= 0 ? W(at(p[2], k), at(p[1], k)) : 0
        }
        var acc = 0.0
        for i in 0..<nd {
            let f24 = blend(i - 1), f48 = blend(i - 2), today = blend(i)
            let pow = clamp((f24 + 0.5 * f48 + 0.35 * today) / 35)
            let baseCm = o.scBase + 0.5 * acc
            acc += today
            let base = clamp(baseCm / 70)
            let sky = clamp((at(d.sun, i) ?? 0) / 7.5)
            let gust = at(d.wg, i) ?? 0
            let calm = clamp(1 - (gust - 45) / 45)
            let rn = at(d.rn, i) ?? 0
            let rain = rn > 1 ? min(18, rn * 1.5) : 0
            var s = 100 * (0.45 * pow + 0.2 * base + 0.2 * sky + 0.15 * calm) - rain
            if baseCm < 15 { s = min(s, 20) } else if baseCm < 30 { s = min(s, 45) }
            if gust >= 95 { s = min(s, 35) } else if gust >= 80 { s = min(s, 55) }
            o.ride.append(Int(clamp(s, 0, 100).rounded()))
            o.fresh.append(Int(f24.rounded()))
            var t: [Derived.Tag] = []
            if baseCm < 15 { t.append(.thin) }
            if f24 >= 15 && calm > 0.35 { t.append(.powder) }
            if today >= 10 { t.append(.storm) }
            if sky >= 0.7 && today < 3 { t.append(.bluebird) }
            if gust >= 75 { t.append(.wind) }
            if rain >= 4 { t.append(.rain) }
            o.tags.append(t)
        }
        for i in 1..<max(1, nd) where o.ride[i] > o.ride[o.best] { o.best = i }
        o.rideMax = o.ride.isEmpty ? 0 : o.ride[o.best]

        var k = 0
        for i in 1..<max(1, min(7, sfP.count)) where (at(sfP, i) ?? 0) > (at(sfP, k) ?? 0) { k = i }
        if (at(sfP, k) ?? 0) >= 3, let tq = at(d.tx, k) {
            o.quality = tq <= -6 ? "cold smoke" : tq <= -2 ? "dry powder" : tq <= 0.5 ? "dense" : "wet / heavy"
        }

        if let mp = x.mp {
            o.status = mp.status
            o.open = mp.status.lowercased().contains("open")
            o.lo = mp.lo; o.lt = mp.lt > 0 ? mp.lt : r.lifts; o.ko = mp.ko; o.kt = mp.kt > 0 ? mp.kt : r.km
        } else {
            o.lt = r.lifts; o.kt = r.km
        }
        if let l = bf?.lifts, let re = try? NSRegularExpression(pattern: #"(\d+)?\s*(?:van|of|/)\s*(\d+)"#),
           let m = re.firstMatch(in: l, range: NSRange(l.startIndex..., in: l)) {
            let a = Range(m.range(at: 1), in: l).flatMap { Int(l[$0]) } ?? 0
            if let tr = Range(m.range(at: 2), in: l), let b = Int(l[tr]) {
                o.bfLifts = (a, b)
                if a > o.lo { o.lo = a; o.lt = b; o.liftSrc = "bergfex" }
            }
        }
        return o
    }

    static func deriveAll(_ resorts: [Resort], _ data: DataSet) -> [String: Derived] {
        var out: [String: Derived] = [:]
        for r in resorts { if let x = data.areas[r.id], let v = derive(r, x) { out[r.id] = v } }
        for (i, id) in out.keys.sorted(by: { out[$0]!.score > out[$1]!.score }).enumerated() { out[id]!.rank = i + 1 }
        return out
    }
}

// MARK: - Travel from the home location

struct Home: Equatable {
    var name: String
    var lat: Double
    var lon: Double
    static let noordwijk = Home(name: "Noordwijk aan Zee", lat: 52.24, lon: 4.43)
    var isDefault: Bool { abs(lat - Home.noordwijk.lat) < 0.02 && abs(lon - Home.noordwijk.lon) < 0.02 }

    static let cities: [Home] = [
        noordwijk, .init(name: "Amsterdam", lat: 52.37, lon: 4.9), .init(name: "Rotterdam", lat: 51.92, lon: 4.48),
        .init(name: "The Hague", lat: 52.08, lon: 4.31), .init(name: "Utrecht", lat: 52.09, lon: 5.12),
        .init(name: "Eindhoven", lat: 51.44, lon: 5.47), .init(name: "Groningen", lat: 53.22, lon: 6.57),
        .init(name: "Zwolle", lat: 52.51, lon: 6.09), .init(name: "Arnhem", lat: 51.98, lon: 5.91),
        .init(name: "Breda", lat: 51.59, lon: 4.78), .init(name: "Maastricht", lat: 50.85, lon: 5.69),
        .init(name: "Antwerp", lat: 51.22, lon: 4.4), .init(name: "Brussels", lat: 50.85, lon: 4.35),
        .init(name: "Luxembourg", lat: 49.61, lon: 6.13), .init(name: "Cologne", lat: 50.94, lon: 6.96),
        .init(name: "Düsseldorf", lat: 51.23, lon: 6.78), .init(name: "Frankfurt", lat: 50.11, lon: 8.68),
        .init(name: "Stuttgart", lat: 48.78, lon: 9.18), .init(name: "Munich", lat: 48.14, lon: 11.58),
        .init(name: "Paris", lat: 48.86, lon: 2.35), .init(name: "Lyon", lat: 45.76, lon: 4.84),
        .init(name: "Strasbourg", lat: 48.58, lon: 7.75), .init(name: "London", lat: 51.51, lon: -0.13),
        .init(name: "Milan", lat: 45.46, lon: 9.19), .init(name: "Basel", lat: 47.56, lon: 7.59),
        .init(name: "Zürich", lat: 47.38, lon: 8.54), .init(name: "Bern", lat: 46.95, lon: 7.45),
        .init(name: "Lausanne", lat: 46.52, lon: 6.63), .init(name: "Geneva", lat: 46.2, lon: 6.14),
    ]
}

struct Travel { let km: Int; let minutes: Int; let estimate: Bool }

enum TravelCalc {
    static func hav(_ a: Double, _ b: Double, _ c: Double, _ d: Double) -> Double {
        let f = Double.pi / 180, x = (d - b) * f * cos((a + c) / 2 * f), y = (c - a) * f
        return 6371 * (x * x + y * y).squareRoot()
    }
    /// Route data exists from Noordwijk; other homes are estimated from the straight-line distance.
    static func travel(_ r: Resort, from h: Home) -> Travel {
        if h.isDefault { return Travel(km: r.kmDrive, minutes: r.minDrive, estimate: false) }
        let h0 = hav(Home.noordwijk.lat, Home.noordwijk.lon, r.lat, r.lon), d = hav(h.lat, h.lon, r.lat, r.lon)
        let t = clamp((d - 150) / 450)
        let km = d * (1.35 + (Double(r.kmDrive) / h0 - 1.35) * t) + (d < 150 ? 8 : 0)
        let speed = 62 + (Double(r.kmDrive) / Double(max(1, r.minDrive)) * 60 - 62) * t
        let minutes = max(10, Int((km / speed * 60 / 5).rounded()) * 5)
        return Travel(km: Int(km.rounded()), minutes: minutes, estimate: true)
    }
    static func hm(_ m: Int) -> String { String(format: "%dh%02d", m / 60, m % 60) }
}
