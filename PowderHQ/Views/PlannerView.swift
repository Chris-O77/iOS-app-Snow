import SwiftUI

/// Day-by-day planner: pick a day (or "best day"), see the top picks and a ride-score matrix.
struct PlannerView: View {
    @EnvironmentObject var store: Store
    @State private var day = -1
    @State private var metric = Metric.ride

    enum Metric: String, CaseIterable, Identifiable {
        case ride = "Ride score", snow = "Snowfall", chance = "Powder chance"
        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    dayPicker
                    picks
                    Picker("Show", selection: $metric) { ForEach(Metric.allCases) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented)
                    matrix
                    legend
                }
                .padding(.horizontal)
                .padding(.bottom, 24)
            }
            .background(Theme.ground)
            .refreshable { await store.refresh(manual: true) }
            .navigationTitle("Day planner")
            .toolbar { UpdatedButton() }
            .navigationDestination(for: String.self) { DetailView(id: $0) }
        }
    }

    private var nd: Int { min(8, store.days.count) }

    private var dayPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("Best day", selected: day == -1) { day = -1 }
                ForEach(0..<nd, id: \.self) { i in
                    chip(Day.label(store.days[i]), selected: day == i, weekend: Day.isWeekend(store.days[i])) { day = i }
                }
            }
        }
    }

    private func chip(_ t: String, selected: Bool, weekend: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(t).font(.subheadline.weight(.semibold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(selected ? Theme.accent : Theme.card, in: Capsule())
                .foregroundStyle(selected ? Color(.systemBackground) : (weekend ? Theme.accent : .primary))
        }
        .buttonStyle(.plain)
    }

    private var picks: some View {
        let list = store.filtered.compactMap { r -> (Resort, Derived, Int)? in
            guard let v = store.derived[r.id] else { return nil }
            let i = day < 0 ? v.best : day
            return v.ride.indices.contains(i) ? (r, v, i) : nil
        }.sorted { $0.1.ride[$0.2] > $1.1.ride[$1.2] }.prefix(3)
        return VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: day < 0 ? "Where to ride this week" : "Where to ride on \(Day.long(store.days[day]))",
                         sub: day < 0 ? "each area on its best day" : "highest ride scores that day")
            if list.isEmpty { Text("No area matches the filters.").foregroundStyle(.secondary) }
            ForEach(Array(list), id: \.0.id) { item in
                let (r, v, i) = item
                NavigationLink(value: r.id) {
                    HStack(spacing: 12) {
                        let ri = Theme.rIndex(v.ride[i])
                        Text("\(v.ride[i])").font(.signage(24)).frame(width: 52, height: 52)
                            .background(Theme.r[ri], in: RoundedRectangle(cornerRadius: 10)).foregroundStyle(Theme.rText[ri])
                        VStack(alignment: .leading, spacing: 2) {
                            Text(r.name).font(.headline)
                            Text(pickLine(r, v, i)).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                    .padding(10)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func pickLine(_ r: Resort, _ v: Derived, _ i: Int) -> String {
        let d = store.area(r.id)?.d
        var parts = [String]()
        if day < 0 { parts.append(Day.label(store.days[i])) }
        parts.append(Score.rideWord(v.ride[i]))
        parts.append("\(v.fresh[i]) cm fresh")
        if let s = d.flatMap({ at($0.sun, i) }) { parts.append("\(s) h sun") }
        if let g = d.flatMap({ at($0.wg, i) }) { parts.append("gusts \(Int(g)) km/h") }
        parts += v.tags[i].map(\.label)
        return parts.joined(separator: " · ")
    }

    private func value(_ r: Resort, _ i: Int) -> Double? {
        let v = store.derived[r.id]!, x = store.area(r.id)!
        switch metric {
        case .ride: return Double(v.ride[i])
        case .snow: return at(x.sfPeak, i)
        case .chance: return x.ens.flatMap { $0.t0 == store.days.first ? at($0.pd, i) : nil }
        }
    }

    private func cellColor(_ m: Double?) -> (Color, Color) {
        guard let m else { return (Theme.q[0], Theme.qText[0]) }
        switch metric {
        case .ride: let i = Theme.rIndex(Int(m)); return (Theme.r[i], Theme.rText[i])
        case .snow: let i = Theme.qDay(m); return (Theme.q[i], Theme.qText[i])
        case .chance: let i = m < 5 ? 0 : min(7, 1 + Int(m) / 15); return (Theme.q[i], Theme.qText[i])
        }
    }

    private var matrix: some View {
        let rows = store.filtered.sorted { a, b in
            if day < 0 { return store.derived[a.id]!.rideMax > store.derived[b.id]!.rideMax }
            return (value(a, day) ?? -1) > (value(b, day) ?? -1)
        }
        return LazyVStack(alignment: .leading, spacing: 8) {
            ForEach(rows) { r in
                NavigationLink(value: r.id) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(r.shortName).font(.footnote.weight(.semibold))
                            if store.derived[r.id]!.open { Text("open").font(.caption2).foregroundStyle(Theme.good) }
                        }
                        HStack(spacing: 3) {
                            ForEach(0..<nd, id: \.self) { i in
                                let m = value(r, i), c = cellColor(m)
                                Text(m.map { metric == .chance ? "\(Int($0))%" : "\(Int($0.rounded()))" } ?? "–")
                                    .font(.signage(13))
                                    .frame(maxWidth: .infinity, minHeight: 26)
                                    .background(c.0, in: RoundedRectangle(cornerRadius: 4))
                                    .foregroundStyle(c.1)
                                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Theme.accent, lineWidth: day == i ? 2 : 0))
                            }
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var legend: some View {
        HStack(spacing: 6) {
            Text(metric == .ride ? "poor" : "0").font(.caption2).foregroundStyle(.secondary)
            HStack(spacing: 0) { ForEach(0..<8, id: \.self) { (metric == .ride ? Theme.r[$0] : Theme.q[$0]).frame(width: 18, height: 8) } }
            Text(metric == .ride ? "epic" : metric == .snow ? "40+ cm" : "100%").font(.caption2).foregroundStyle(.secondary)
            Spacer()
        }
    }
}
