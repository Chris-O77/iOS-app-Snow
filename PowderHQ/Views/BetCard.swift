import SwiftUI
import Charts

/// One of the five "best bets" cards: snowfall bars with a wind line, ride scores, and the key facts.
struct BetCard: View {
    @EnvironmentObject var store: Store
    let rank: Int
    let resort: Resort

    var body: some View {
        let v = store.derived[resort.id]!
        let x = store.area(resort.id)!
        Card {
            HStack(alignment: .top, spacing: 10) {
                Text("\(rank)").font(.signage(24)).foregroundStyle(.tertiary).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(resort.name).font(.headline)
                    Text("\(resort.region) · \(resort.base)–\(resort.top) m · \(Int(v.kt)) km").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                StatusPill(v: v)
                FavouriteButton(id: resort.id)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(Int(v.fall.rounded()))").font(.signage(40)).foregroundStyle(Theme.accent)
                Text("cm at the peak, 7 days").font(.footnote).foregroundStyle(.secondary)
            }
            Text([v.wp?[0] != nil ? "model + wePowder" : "model",
                  x.ens.map { "ensemble \(Int(at($0.tot, 0) ?? 0))–\(Int(at($0.tot, 2) ?? 0)) cm" },
                  v.quality].compactMap { $0 }.joined(separator: " · "))
                .font(.caption).foregroundStyle(.secondary)

            SnowWindChart(days: Array(store.days.prefix(7)), snow: Array(x.sfPeak.prefix(7)), wind: Array((x.d?.ws ?? []).prefix(7)))
                .frame(height: 70)
            HStack(spacing: 3) { ForEach(0..<min(7, v.ride.count), id: \.self) { RideChip(value: v.ride[$0]) } }
            HStack(spacing: 3) {
                ForEach(Array(store.days.prefix(7)), id: \.self) { d in
                    VStack(spacing: 0) { Text(Day.weekday(d)).fontWeight(.semibold); Text(Day.dayNum(d)).foregroundStyle(.secondary) }
                        .font(.caption2).frame(maxWidth: .infinity)
                }
            }
            HStack(spacing: 12) {
                Label("snow cm", systemImage: "square.fill").foregroundStyle(Theme.q[4])
                Label("wind, top = 60 km/h", systemImage: "line.diagonal").foregroundStyle(.primary)
            }
            .font(.caption2).labelStyle(.titleAndIcon)

            Divider()
            LevelTable(v: v)
            Divider()
            Facts(resort: resort, v: v, x: x)
        }
    }
}

struct SnowWindChart: View {
    let days: [String]
    let snow: [Double?]
    let wind: [Double?]
    var body: some View {
        let maxSnow = max(10, snow.compactMap { $0 }.max() ?? 10)
        Chart {
            ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                BarMark(x: .value("Day", Day.label(d)), y: .value("Snow", at(snow, i) ?? 0))
                    .foregroundStyle(Theme.q[4])
                    .cornerRadius(3)
            }
            ForEach(Array(days.enumerated()), id: \.offset) { i, d in
                if let w = at(wind, i) {
                    LineMark(x: .value("Day", Day.label(d)), y: .value("Wind", min(w, 60) / 60 * maxSnow), series: .value("s", "wind"))
                        .foregroundStyle(Theme.windLine)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                    PointMark(x: .value("Day", Day.label(d)), y: .value("Wind", min(w, 60) / 60 * maxSnow))
                        .foregroundStyle(Theme.wind(w))
                        .symbolSize(30)
                }
            }
        }
        .chartYScale(domain: 0...maxSnow)
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .accessibilityLabel("Snowfall and wind for the next 7 days")
    }
}

/// Valley / mid / peak table: forecast snowfall (blue) and snow on the ground now.
struct LevelTable: View {
    let v: Derived
    var body: some View {
        Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 4) {
            GridRow {
                Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                ForEach(["valley", "mid", "peak"], id: \.self) { Text($0).font(.caption2).foregroundStyle(.secondary) }
            }
            GridRow {
                HStack(spacing: 3) { Text("Snow fall"); Text("7 d, cm").font(.caption2).foregroundStyle(.secondary) }
                    .gridColumnAlignment(.leading)
                ForEach(0..<3, id: \.self) { k in
                    Text("\(Int(v.fallLevels[k].rounded()))").fontWeight(.bold).foregroundStyle(Theme.accent).monospacedDigit()
                }
            }
            GridRow {
                HStack(spacing: 3) { Text("Snow now"); Text("cm").font(.caption2).foregroundStyle(.secondary) }
                ForEach(0..<3, id: \.self) { k in
                    Text(v.sv[k].map { "\(Int($0))" } ?? "–").fontWeight(.semibold).monospacedDigit()
                }
            }
        }
        .font(.footnote)
    }
}

struct Facts: View {
    @EnvironmentObject var store: Store
    let resort: Resort, v: Derived, x: AreaData
    var body: some View {
        let t = store.travel(resort)
        Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 5) {
            row("Measured") {
                if let s = x.imis, let hs = s.hs { Text("\(Int(hs)) cm" + (s.hn.map { $0 > 0 ? " · +\(Int($0)) new" : "" } ?? "")) } else { Text("–") }
            }
            row("Wind / gust") {
                HStack(spacing: 2) {
                    Text("\(Int(v.wAvg.rounded()))").foregroundStyle(Theme.wind(v.wAvg))
                    Text("/")
                    Text("\(Int(v.gMax.rounded()))").foregroundStyle(Theme.gust(v.gMax))
                    Text("km/h")
                }
            }
            row("Avalanche") { AvalancheBadge(av: x.av) }
            row("Lifts") { LiftBar(v: v) }
            row("Best day") {
                HStack(spacing: 4) {
                    Text(store.days.indices.contains(v.best) ? Day.label(store.days[v.best]) : "–").fontWeight(.semibold)
                    Text("· \(v.rideMax)")
                    ForEach(v.tags.indices.contains(v.best) ? v.tags[v.best] : [], id: \.self) { Image(systemName: $0.symbol) }
                }
            }
            row("Drive") { Text((t.estimate ? "≈ " : "") + "\(TravelCalc.hm(t.minutes)) · \(t.km) km") }
        }
        .font(.footnote)
    }

    @ViewBuilder
    private func row<V: View>(_ label: String, @ViewBuilder _ value: () -> V) -> some View {
        GridRow {
            Text(label).foregroundStyle(.secondary)
            value().frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}
