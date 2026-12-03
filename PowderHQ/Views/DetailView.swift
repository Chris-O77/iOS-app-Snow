import SwiftUI
import Charts

/// Everything about one area.
struct DetailView: View {
    @EnvironmentObject var store: Store
    let id: String

    var body: some View {
        if let r = store.resort(id), let v = store.derived[id], let x = store.area(id) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header(r, v)
                    snowOnGround(r, v, x)
                    daily(r, v, x)
                    if let h = x.h, !h.sf.isEmpty { section("Hour by hour, 6 days") { HourlyCharts(h: h, days: store.days) } }
                    if !x.models.isEmpty { section("Do the models agree?") { ModelsChart(r: r, x: x, days: store.days) } }
                    avalanche(r, x)
                    if let bf = x.bf { bergfex(bf) }
                    lifts(v, x)
                    travel(r)
                    links(r)
                }
                .padding()
            }
            .background(Theme.ground)
            .navigationTitle(r.shortName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { FavouriteButton(id: id) } }
        } else {
            ContentUnavailableView("Area not found", systemImage: "mountain.2")
        }
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.signage(14)).foregroundStyle(.secondary)
            Card { c() }
        }
    }

    private func stat(_ label: String, _ value: String, _ unit: String = "", _ note: String = "", color: Color = .primary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value).font(.signage(22)).foregroundStyle(color)
                if !unit.isEmpty { Text(unit).font(.caption).foregroundStyle(.secondary) }
            }
            if !note.isEmpty { Text(note).font(.caption2).foregroundStyle(.secondary).lineLimit(2) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 10))
    }

    // MARK: sections

    private func header(_ r: Resort, _ v: Derived) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(r.name).font(.title2.weight(.bold))
            Text("\(r.region) · \(r.base)–\(r.top) m · \(Int(v.kt)) km of piste · rank \(v.rank) of \(store.derived.count)")
                .font(.footnote).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                stat("Powder score", "\(Int(v.score.rounded()))", "", "snow \(Int(v.scFall.rounded())) + base \(Int((0.3 * v.scBase).rounded())) + fresh \(Int((0.5 * v.scRecent).rounded())) − wind \(Int(v.scWind.rounded()))")
                stat("Next 7 days", "\(Int(v.fall.rounded()))", "cm", store.area(r.id)?.ens.map { "range \(Int(at($0.tot, 0) ?? 0))–\(Int(at($0.tot, 2) ?? 0)) cm" } ?? "at the peak", color: Theme.accent)
                stat("Best day", store.days.indices.contains(v.best) ? Day.label(store.days[v.best]) : "–", "", "ride score \(v.rideMax), \(Score.rideWord(v.rideMax))")
                stat("Status", v.status ?? "?", "", "\(v.lo)/\(v.lt) lifts · \(Int(v.ko))/\(Int(v.kt)) km", color: v.open ? Theme.good : .secondary)
            }
        }
    }

    private func snowOnGround(_ r: Resort, _ v: Derived, _ x: AreaData) -> some View {
        section("Snow on the ground") {
            HStack(spacing: 8) {
                ForEach(0..<3, id: \.self) { k in
                    stat(["Valley \(r.base) m", "Mid \(r.mid) m", "Peak \(r.top) m"][k], v.sv[k].map { "\(Int($0))" } ?? "–", "cm",
                         (v.svFromResort[k] ? "resort report" : "model") + (v.past7[k].map { " · \(Int($0)) cm fell in 7 d" } ?? ""))
                }
            }
            LevelTable(v: v)
            if let s = x.imis, let hs = s.hs {
                Text("Measured nearby: **\(Int(hs)) cm**\(s.hn.map { ", \(Int($0)) cm new in 24 h" } ?? "") · SLF station \(s.label), \(s.elev) m, \(String(format: "%.1f", s.km)) km away")
                    .font(.footnote)
            }
            if let wp = v.wp {
                Text("wePowder, next 6 days: top \(fmt(wp[0])) · mid \(fmt(wp[1])) · valley \(fmt(wp[2])) cm").font(.footnote)
            }
            if let rec = v.wrec, rec.contains(where: { $0 != nil }) {
                Text("wePowder, latest snowfall: top \(fmt(rec[0])) · mid \(fmt(rec[1])) · valley \(fmt(rec[2])) cm (\(v.wwhen ?? ""))").font(.footnote)
            }
            if let q = v.quality { Text("Quality of the coming snow: \(q)").font(.footnote) }
        }
    }

    private func fmt(_ d: Double?) -> String { d.map { "\(Int($0))" } ?? "–" }

    private func daily(_ r: Resort, _ v: Derived, _ x: AreaData) -> some View {
        let n = min(8, store.days.count)
        let d = x.d
        return section("Daily forecast") {
            DailyChart(days: Array(store.days.prefix(n)), snow: Array(x.sfPeak.prefix(n)),
                       ens: x.ens.flatMap { $0.t0 == store.days.first ? $0 : nil })
                .frame(height: 150)
            ScrollView(.horizontal, showsIndicators: false) {
                Grid(alignment: .center, horizontalSpacing: 10, verticalSpacing: 6) {
                    GridRow {
                        Text("").gridColumnAlignment(.leading)
                        ForEach(0..<n, id: \.self) { i in Text(Day.label(store.days[i])).font(.caption2.weight(.semibold)) }
                    }
                    Divider()
                    GridRow {
                        Text("Ride")
                        ForEach(0..<n, id: \.self) { i in RideChip(value: v.ride[i]).frame(width: 34) }
                    }
                    GridRow {
                        Text("Weather")
                        ForEach(0..<n, id: \.self) { i in
                            HStack(spacing: 1) {
                                Image(systemName: weatherSymbol(at(d?.wc ?? [], i)))
                                ForEach(v.tags[i].filter { $0 == .powder || $0 == .wind }, id: \.self) { Image(systemName: $0.symbol).font(.caption2) }
                            }
                        }
                    }
                    numRow("Snow peak", n) { at(x.sfLevels?[2] ?? d?.sf ?? [], $0) }.fontWeight(.semibold)
                    if let l = x.sfLevels {
                        numRow("Snow mid", n) { at(l[1], $0) }
                        numRow("Snow valley", n) { at(l[0], $0) }
                    }
                    numRow("Rain mm", n) { at(d?.rn ?? [], $0) }
                    GridRow {
                        Text("Wind")
                        ForEach(0..<n, id: \.self) { i in
                            let w = at(d?.ws ?? [], i)
                            Text(w.map { "\(Int($0))" } ?? "–").foregroundStyle(w.map(Theme.wind) ?? Color.secondary)
                        }
                    }
                    GridRow {
                        Text("Gusts")
                        ForEach(0..<n, id: \.self) { i in
                            let g = at(d?.wg ?? [], i)
                            Text(g.map { "\(Int($0))" } ?? "–").foregroundStyle(g.map(Theme.gust) ?? Color.secondary)
                        }
                    }
                    GridRow {
                        Text("Temp °C")
                        ForEach(0..<n, id: \.self) { i in Text("\(fmt(at(d?.tn ?? [], i)))/\(fmt(at(d?.tx ?? [], i)))") }
                    }
                    numRow("Sun h", n, decimals: true) { at(d?.sun ?? [], $0) }
                    numRow("Snow line", n) { at(d?.fl ?? [], $0).map { max(0, (($0 - 300) / 50).rounded() * 50) } }
                }
                .font(.caption)
                .monospacedDigit()
            }
            Text("Snowfall in cm. Wind, temperature and rain at \(r.elev) m, about 70% of the height. Wind in km/h.")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func numRow(_ label: String, _ n: Int, decimals: Bool = false, _ f: @escaping (Int) -> Double?) -> some View {
        GridRow {
            Text(label).gridColumnAlignment(.leading)
            ForEach(0..<n, id: \.self) { i in
                Text(f(i).map { decimals ? String(format: "%.1f", $0) : "\(Int($0.rounded()))" } ?? "–")
            }
        }
    }

    private func weatherSymbol(_ code: Double?) -> String {
        guard let c = code.map({ Int($0) }) else { return "questionmark" }
        switch c {
        case 0: return "sun.max"
        case 1, 2: return "cloud.sun"
        case 3: return "cloud"
        case 45, 48: return "cloud.fog"
        case 51...57: return "cloud.drizzle"
        case 61...67, 80...82: return "cloud.rain"
        case 71...77, 85, 86: return "cloud.snow"
        case 95...99: return "cloud.bolt"
        default: return "cloud"
        }
    }

    private func avalanche(_ r: Resort, _ x: AreaData) -> some View {
        section("Avalanche danger") {
            if let a = x.av {
                HStack { AvalancheBadge(av: a); Text(a.name.capitalized).font(.headline) }
                if !a.problems.isEmpty { Text("Problems: " + a.problems.joined(separator: ", ")).font(.footnote) }
                if !a.aspects.isEmpty { Text("Critical aspects: \(a.aspects.joined(separator: " "))" + (a.above.map { " above \($0) m" } ?? "")).font(.footnote) }
                Text("SLF region \(a.region)" + (store.data?.avValid.map { " · valid until \(Day.stamp($0))" } ?? "")).font(.caption).foregroundStyle(.secondary)
                Link("Full SLF bulletin", destination: URL(string: "https://whiterisk.ch/en/conditions")!).font(.footnote)
            } else {
                Text("Outside the Swiss bulletin.").font(.footnote)
                Link(r.canton == "FRA" ? "Météo-France mountain bulletin" : "AINEVA bulletin",
                     destination: URL(string: r.canton == "FRA" ? "https://meteofrance.com/meteo-montagne" : "https://bollettini.aineva.it/")!).font(.footnote)
            }
        }
    }

    private func bergfex(_ bf: Bergfex) -> some View {
        section("Resort snow report (bergfex)") {
            let rows: [(String, String?)] = [
                ("Reported", bf.date), ("Mountain", bf.mtn.map { "\(Int($0)) cm" + (bf.mtnNew.map { " (\(Int($0)) cm new)" } ?? "") }),
                ("Valley", bf.val.map { "\(Int($0)) cm" }), ("Snow condition", bf.cond), ("Piste condition", bf.piste),
                ("Last snowfall", bf.last), ("Lifts", bf.lifts), ("Pistes open", bf.km), ("Avalanche level", bf.aval),
            ]
            ForEach(rows.filter { $0.1 != nil }, id: \.0) { row in
                HStack(alignment: .top) { Text(row.0).foregroundStyle(.secondary); Spacer(); Text(row.1!).multilineTextAlignment(.trailing) }.font(.footnote)
            }
            if let n = bf.note { Text(n).font(.caption).foregroundStyle(.secondary) }
        }
    }

    private func lifts(_ v: Derived, _ x: AreaData) -> some View {
        section("Lifts and season") {
            HStack { Text("Magic Pass").foregroundStyle(.secondary); Spacer(); Text(x.mp.map { "\($0.lo)/\($0.lt) lifts · \(Int($0.ko))/\(Int($0.kt)) km" } ?? "–") }.font(.footnote)
            if let b = v.bfLifts { HStack { Text("bergfex").foregroundStyle(.secondary); Spacer(); Text("\(b.0)/\(b.1) lifts") }.font(.footnote) }
            if let o = x.mp?.opening, !o.isEmpty { Text(o).font(.caption).foregroundStyle(.secondary) }
        }
    }

    private func travel(_ r: Resort) -> some View {
        let t = store.travel(r)
        return section("Getting there from \(store.home.name)") {
            HStack { Text("Car").foregroundStyle(.secondary); Spacer(); Text("\(t.estimate ? "roughly " : "")\(t.km) km · about \(TravelCalc.hm(t.minutes))") }.font(.footnote)
            if t.estimate { Text("Estimate from the straight-line distance, without traffic or stops.").font(.caption2).foregroundStyle(.secondary) }
            HStack(alignment: .top) { Text("Public transport").foregroundStyle(.secondary); Spacer(); Text(r.train).multilineTextAlignment(.trailing) }.font(.footnote)
        }
    }

    private func links(_ r: Resort) -> some View {
        section("Links") {
            linkRow("Magic Pass page and webcams", "https://www.magicpass.ch/en/ski-resorts/\(r.mpSlug)")
            if !r.bfSlug.isEmpty {
                linkRow("bergfex snow report", "https://nl.bergfex.com/\(r.bfSlug)/schneebericht/")
                linkRow("bergfex webcams", "https://nl.bergfex.com/\(r.bfSlug)/webcams/")
            }
            linkRow("wePowder forecast", "https://wepowder.com/nl/forecast")
            linkRow("Route in Apple Maps", "https://maps.apple.com/?saddr=\(store.home.lat),\(store.home.lon)&daddr=\(r.lat),\(r.lon)&dirflg=d")
            linkRow("SBB timetable", "https://www.sbb.ch/en?stops=\(r.station.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")")
        }
    }

    @ViewBuilder private func linkRow(_ t: String, _ u: String) -> some View {
        if let url = URL(string: u) {
            Link(destination: url) { HStack { Text(t); Spacer(); Image(systemName: "arrow.up.right") } }.font(.subheadline)
        }
    }
}

// MARK: - Charts

struct DailyChart: View {
    let days: [String]
    let snow: [Double?]
    let ens: Ensemble?
    var body: some View {
        Chart {
            ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                BarMark(x: .value("Day", Day.label(d)), y: .value("cm", at(snow, i) ?? 0), width: .ratio(0.55))
                    .foregroundStyle(Theme.q[4]).cornerRadius(4)
                if let e = ens, let lo = at(e.p10, i), let hi = at(e.p90, i) {
                    RuleMark(x: .value("Day", Day.label(d)), yStart: .value("p10", lo), yEnd: .value("p90", hi))
                        .foregroundStyle(Color.primary).lineStyle(StrokeStyle(lineWidth: 1.5))
                }
            }
        }
        .chartYAxisLabel("cm at the peak")
        .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.caption2) } }
    }
}

struct HourlyCharts: View {
    let h: Hourly
    let days: [String]
    var body: some View {
        let n = h.sf.count
        VStack(alignment: .leading, spacing: 10) {
            Text("Snowfall, cm per 3 h").font(.caption).foregroundStyle(.secondary)
            Chart {
                ForEach(0..<n, id: \.self) { i in BarMark(x: .value("h", i), y: .value("cm", at(h.sf, i) ?? 0)).foregroundStyle(Theme.q[4]) }
            }
            .chartXAxis { dayAxis(n) }
            .frame(height: 70)
            Text("Temperature °C and gusts km/h").font(.caption).foregroundStyle(.secondary)
            Chart {
                ForEach(0..<n, id: \.self) { i in
                    if let t = at(h.t, i) { LineMark(x: .value("h", i), y: .value("°C", t), series: .value("s", "Temperature")).foregroundStyle(by: .value("s", "Temperature")) }
                }
                RuleMark(y: .value("0", 0)).foregroundStyle(.secondary).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
            }
            .chartForegroundStyleScale(["Temperature": Theme.models[1]])
            .chartXAxis { dayAxis(n) }
            .frame(height: 80)
            Chart {
                ForEach(0..<n, id: \.self) { i in
                    if let g = at(h.wg, i) { LineMark(x: .value("h", i), y: .value("km/h", g), series: .value("s", "Gusts")).foregroundStyle(by: .value("s", "Gusts")) }
                }
                RuleMark(y: .value("hold", 75)).foregroundStyle(Theme.bad).lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .annotation(position: .top, alignment: .trailing) { Text("wind-hold risk").font(.caption2).foregroundStyle(Theme.bad) }
            }
            .chartForegroundStyleScale(["Gusts": Theme.models[2]])
            .chartXAxis { dayAxis(n) }
            .frame(height: 80)
        }
    }

    private func dayAxis(_ n: Int) -> some AxisContent {
        AxisMarks(values: Array(stride(from: 0, to: n, by: 8))) { value in
            AxisGridLine()
            AxisValueLabel {
                if let i = value.as(Int.self), days.indices.contains(i / 8) { Text(Day.label(days[i / 8])).font(.caption2) }
            }
        }
    }
}

struct ModelsChart: View {
    let r: Resort
    let x: AreaData
    let days: [String]
    var body: some View {
        let series: [(String, [Double?])] = x.models.map { m in
            var a = 0.0
            return (m.name, m.sf.prefix(7).map { v in v.map { a += $0; return a } })
        }
        let totals = series.map { s in (s.0, s.1.compactMap { $0 }.last ?? 0, s.1.count == 7 && s.1.last! != nil) }
        let full = totals.filter { $0.2 }.map { $0.1 }
        let spread = (full.max() ?? 0) - (full.min() ?? 0), mean = full.isEmpty ? 0 : full.reduce(0, +) / Double(full.count)
        let verdict = full.count < 2 ? "" : spread <= max(10, 0.3 * mean) ? "The models agree closely." :
            spread <= max(20, 0.6 * mean) ? "The models roughly agree." : "The models disagree: treat the totals with caution."
        VStack(alignment: .leading, spacing: 8) {
            Chart {
                ForEach(series, id: \.0) { s in
                    ForEach(Array(s.1.enumerated()), id: \.offset) { i, v in
                        if let v, days.indices.contains(i) {
                            LineMark(x: .value("Day", Day.label(days[i])), y: .value("cm", v), series: .value("Model", s.0))
                                .foregroundStyle(by: .value("Model", s.0))
                        }
                    }
                }
            }
            .chartForegroundStyleScale(domain: series.map(\.0), range: Array(Theme.models.prefix(series.count)))
            .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.caption2) } }
            .frame(height: 150)
            Text(totals.map { "\($0.0) \(Int($0.1)) cm" }.joined(separator: " · ")).font(.footnote.weight(.semibold))
            Text("Running total at \(r.top) m. \(verdict)" + (x.ens?.p30.map { " \(Int($0))% of ensemble runs give 30 cm or more in 7 days." } ?? ""))
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
