import Foundation

// MARK: - Loose JSON helpers (the data file mixes numbers, strings and nulls inside arrays)

typealias JObj = [String: Any]

func num(_ a: Any?) -> Double? { (a as? NSNumber)?.doubleValue }
func nums(_ a: Any?) -> [Double?] { (a as? [Any])?.map { num($0) } ?? [] }
func str(_ a: Any?) -> String? { a as? String }
func at(_ a: [Double?], _ i: Int) -> Double? { i >= 0 && i < a.count ? a[i] : nil }
func sum(_ a: ArraySlice<Double?>) -> Double { a.compactMap { $0 }.reduce(0, +) }
func sum(_ a: [Double?]) -> Double { a.compactMap { $0 }.reduce(0, +) }
func clamp(_ v: Double, _ lo: Double = 0, _ hi: Double = 1) -> Double { max(lo, min(hi, v)) }

// MARK: - Area catalogue (resorts.json)

struct Resort: Identifiable, Hashable {
    let id: String
    let name: String
    let canton: String
    let lat: Double
    let lon: Double
    let base: Int
    let top: Int
    let lifts: Int
    let km: Double
    let mpSlug: String
    let bfSlug: String
    let train: String
    let station: String
    let kmDrive: Int
    let minDrive: Int
    let trainDirect: Bool
    let elev: Int

    var mid: Int { (base + top) / 2 }

    var shortName: String {
        if name.contains("(Arolla)") { return "Dent-Blanche Arolla" }
        if name.contains("(Evol") { return "Dent-Blanche Evolène" }
        return name.components(separatedBy: " (").first ?? name
    }

    var region: String {
        ["VS": "Valais", "VD": "Vaud", "BE": "Bern", "FR": "Fribourg", "NE": "Neuchâtel", "OW": "Obwalden",
         "NW": "Nidwalden", "LU": "Luzern", "IT": "Italy", "FRA": "France"][canton] ?? canton
    }

    init?(_ o: JObj) {
        guard let id = str(o["id"]), let name = str(o["name"]), let lat = num(o["lat"]), let lon = num(o["lon"]) else { return nil }
        self.id = id
        self.name = name
        canton = str(o["canton"]) ?? ""
        self.lat = lat
        self.lon = lon
        base = Int(num(o["base"]) ?? 0)
        top = Int(num(o["top"]) ?? 0)
        lifts = Int(num(o["lifts"]) ?? 0)
        km = num(o["km"]) ?? 0
        mpSlug = str(o["mp"]) ?? ""
        bfSlug = str(o["bf"]) ?? ""
        train = str(o["train"]) ?? ""
        station = str(o["station"]) ?? ""
        kmDrive = Int(num(o["km_drive"]) ?? 0)
        minDrive = Int(num(o["min_drive"]) ?? 0)
        trainDirect = (o["train_direct"] as? Bool) ?? false
        elev = Int(num(o["elev"]) ?? 0)
    }
}

// MARK: - Per-area data (data.json → r[id])

struct Daily {
    var sf: [Double?], rn: [Double?], ws: [Double?], wg: [Double?], wd: [Double?]
    var tx: [Double?], tn: [Double?], wc: [Double?], sun: [Double?], fl: [Double?]
    init(_ o: JObj) {
        sf = nums(o["sf"]); rn = nums(o["rn"]); ws = nums(o["ws"]); wg = nums(o["wg"]); wd = nums(o["wd"])
        tx = nums(o["tx"]); tn = nums(o["tn"]); wc = nums(o["wc"]); sun = nums(o["sun"]); fl = nums(o["fl"])
    }
}

struct Hourly {
    var sf: [Double?], t: [Double?], wg: [Double?], cc: [Double?]
    init(_ o: JObj) { sf = nums(o["sf"]); t = nums(o["t"]); wg = nums(o["wg"]); cc = nums(o["cc"]) }
}

struct Ensemble {
    var t0: String, p10: [Double?], p50: [Double?], p90: [Double?], pd: [Double?], tot: [Double?], p30: Double?
    init(_ o: JObj) {
        t0 = str(o["t0"]) ?? ""; p10 = nums(o["p10"]); p50 = nums(o["p50"]); p90 = nums(o["p90"])
        pd = nums(o["pd"]); tot = nums(o["tot"]); p30 = num(o["p30"])
    }
}

struct Avalanche {
    var level: Int, sub: String, problems: [String], region: String, aspects: [String], above: Int?
    init?(_ a: Any?) {
        guard let a = a as? [Any], a.count >= 4 else { return nil }
        level = Int(num(a[0]) ?? 0)
        sub = str(a[1]) ?? ""
        problems = (str(a[2]) ?? "").split(separator: ",").map { $0.replacingOccurrences(of: "_", with: " ") }
        region = str(a[3]) ?? ""
        aspects = a.count > 4 ? (str(a[4]) ?? "").split(separator: ",").map(String.init) : []
        above = a.count > 5 ? num(a[5]).map { Int($0) } : nil
    }
    static let names = ["no rating", "low", "moderate", "considerable", "high", "very high"]
    var label: String { level == 0 ? "–" : "\(level)\(sub)" }
    var name: String { Avalanche.names[min(max(level, 0), 5)] }
}

struct Station {
    var code: String, label: String, elev: Int, km: Double, hs: Double?, hn: Double?, date: String
    init?(_ a: Any?) {
        guard let a = a as? [Any], a.count >= 7 else { return nil }
        code = str(a[0]) ?? ""; label = str(a[1]) ?? ""; elev = Int(num(a[2]) ?? 0); km = num(a[3]) ?? 0
        hs = num(a[4]); hn = num(a[5]); date = str(a[6]) ?? ""
    }
}

struct MPStatus {
    var status: String, lo: Int, lt: Int, ko: Double, kt: Double, opening: String
    init?(_ a: Any?) {
        guard let a = a as? [Any], a.count >= 5 else { return nil }
        status = str(a[0]) ?? ""; lo = Int(num(a[1]) ?? 0); lt = Int(num(a[2]) ?? 0)
        ko = num(a[3]) ?? 0; kt = num(a[4]) ?? 0; opening = a.count > 5 ? (str(a[5]) ?? "") : ""
    }
}

struct Bergfex {
    var date, cond, piste, last, lifts, km, aval, note: String?
    var mtn, mtnNew, val: Double?
    init(_ o: JObj) {
        date = str(o["date"]); cond = str(o["cond"]); piste = str(o["piste"]); last = str(o["last"])
        lifts = str(o["lifts"]); km = str(o["km"]); aval = str(o["aval"]); note = str(o["note"])
        mtn = num(o["mtn"]); mtnNew = num(o["mtnNew"]); val = num(o["val"])
    }
    var isEmpty: Bool { [date, cond, piste, last, lifts, km, aval, note].allSatisfy { $0 == nil } && mtn == nil && val == nil }
}

struct AreaData {
    var d: Daily?
    var h: Hourly?
    var cur: [Double?] = []
    var dep: [Double?] = [nil, nil, nil]
    var past: [[Double?]]?
    var sfLevels: [[Double?]]?          // [valley, mid, peak] daily snowfall
    var models: [(name: String, sf: [Double?])] = []
    var ens: Ensemble?
    var av: Avalanche?
    var imis: Station?
    var mp: MPStatus?
    var bf: Bergfex?
    var wpr: [Any]?

    init(_ o: JObj) {
        if let x = o["d"] as? JObj { d = Daily(x) }
        if let x = o["h"] as? JObj { h = Hourly(x) }
        cur = nums(o["cur"])
        if let e = o["e"] as? JObj {
            let dp = nums(e["dep"]); if dp.count == 3 { dep = dp }
            if let p = e["past"] as? [Any], p.count == 3 { past = p.map { nums($0) } }
            if let s = e["sf"] as? [Any], s.count == 3 { sfLevels = s.map { nums($0) } }
        }
        if let m = o["mod"] as? JObj {
            let order = ["ECMWF", "ICON", "GFS", "ARPEGE"]
            models = m.keys.sorted { (order.firstIndex(of: $0) ?? 9) < (order.firstIndex(of: $1) ?? 9) }.map { (name: $0, sf: nums(m[$0])) }
        }
        if let x = o["ens"] as? JObj { ens = Ensemble(x) }
        av = Avalanche(o["av"])
        imis = Station(o["imis"])
        mp = MPStatus(o["mp"])
        if let b = o["bf"] as? JObj { let bb = Bergfex(b); if !bb.isEmpty { bf = bb } }
        wpr = o["wpr"] as? [Any]
    }

    var sfPeak: [Double?] { sfLevels?[2] ?? d?.sf ?? [] }
}

struct WPPost: Identifiable { let id: String; let title: String; let date: String }

struct WePowder {
    var alert = false, title: String?, url: String?, date: String?
    var summary: [String] = [], summarisedAt: String?, posts: [WPPost] = []
    init(_ o: JObj?) {
        guard let o else { return }
        alert = (o["alert"] as? Bool) ?? false
        title = str(o["title"]); url = str(o["url"]); date = str(o["date"])
        summary = (o["summary"] as? [String]) ?? []
        summarisedAt = str(o["sumT"])
        posts = ((o["posts"] as? [JObj]) ?? []).compactMap { p in
            guard let t = str(p["t"]), let u = str(p["u"]) else { return nil }
            return WPPost(id: u, title: t, date: str(p["d"]) ?? "")
        }
    }
    /// PowderAlert number of the season, from titles such as "PA#2: …".
    var alertNumber: Int {
        var n = 0
        for t in [title ?? ""] + posts.map(\.title) {
            if let r = t.range(of: #"^PA\s?#\s?(\d+)"#, options: [.regularExpression, .caseInsensitive]) {
                let digits = t[r].filter(\.isNumber)
                n = max(n, Int(digits) ?? 0)
            }
        }
        return n
    }
}

struct SourceState: Identifiable { let id: String; let time: Date?; let ok: Bool }
struct HiScore: Identifiable { let id: String; let name: String; let score: Int; let date: Date? }

struct DataSet {
    var updated: Date
    var days: [String]
    var areas: [String: AreaData]
    var snowLine: [Double?]
    var wp: WePowder
    var avValid: Date?
    var mpOpen: Int?, mpTotal: Int?
    var sources: [SourceState]
    var hiscore: [HiScore]

    init?(_ o: JObj) {
        guard let u = str(o["updated"]), let d = ISO.date(u), let days = o["days"] as? [String], let r = o["r"] as? JObj else { return nil }
        updated = d
        self.days = days
        areas = r.compactMapValues { ($0 as? JObj).map(AreaData.init) }
        snowLine = nums(o["sl"])
        wp = WePowder(o["wp"] as? JObj)
        avValid = str(o["av_valid"]).flatMap(ISO.date)
        if let m = o["mpAll"] as? JObj { mpOpen = num(m["open"]).map { Int($0) }; mpTotal = num(m["n"]).map { Int($0) } }
        sources = ((o["src"] as? JObj) ?? [:]).map { k, v in
            let s = v as? JObj
            return SourceState(id: k, time: str(s?["t"]).flatMap(ISO.date), ok: (s?["ok"] as? Bool) ?? false)
        }.sorted { $0.id < $1.id }
        hiscore = ((o["hiscore"] as? [JObj]) ?? []).compactMap { h in
            guard let id = str(h["id"]), let s = num(h["score"]) else { return nil }
            return HiScore(id: id, name: str(h["name"]) ?? id, score: Int(s), date: str(h["date"]).flatMap(ISO.date))
        }
    }
}

// MARK: - Dates

enum ISO {
    private static let f1: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
    private static let f2 = ISO8601DateFormatter()
    static func date(_ s: String) -> Date? { f1.date(from: s) ?? f2.date(from: s) }
}

enum Day {
    static let tz = TimeZone(identifier: "Europe/Zurich")!
    private static let parser: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_GB"); f.timeZone = tz; f.dateFormat = "yyyy-MM-dd HH"; return f }()
    private static func fmt(_ p: String) -> DateFormatter { let f = DateFormatter(); f.locale = Locale(identifier: "en_GB"); f.timeZone = tz; f.dateFormat = p; return f }
    private static let fWeekday = fmt("EEE"), fDayNum = fmt("d"), fLong = fmt("EEEE d MMM"), fStamp = fmt("EEE d MMM, HH:mm"), fShort = fmt("d MMM")
    static func date(_ s: String) -> Date? { parser.date(from: s + " 12") }
    static func weekday(_ s: String) -> String { date(s).map { String(fWeekday.string(from: $0).prefix(2)) } ?? "" }
    static func dayNum(_ s: String) -> String { date(s).map { fDayNum.string(from: $0) } ?? "" }
    static func label(_ s: String) -> String { "\(weekday(s)) \(dayNum(s))" }
    static func long(_ s: String) -> String { date(s).map { fLong.string(from: $0) } ?? s }
    static func shortDate(_ s: String) -> String { date(s).map { fShort.string(from: $0) } ?? s }
    static func isWeekend(_ s: String) -> Bool {
        guard let d = date(s) else { return false }
        var c = Calendar(identifier: .gregorian); c.timeZone = tz
        return c.isDateInWeekend(d)
    }
    static func stamp(_ d: Date) -> String { fStamp.string(from: d) }
}
