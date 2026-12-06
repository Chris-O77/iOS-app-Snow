import SwiftUI
import Charts

struct OverviewView: View {
    @EnvironmentObject var store: Store
    @State private var showAlertText = false

    var body: some View {
        NavigationStack {
            ScrollView {
                if let data = store.data {
                    VStack(alignment: .leading, spacing: 16) {
                        if let m = store.message { Text(m).font(.footnote).foregroundStyle(.secondary) }
                        AlertBadge(showText: $showAlertText)
                        if showAlertText { AlertText() }
                        SnowLineStrip(days: data.days, line: data.snowLine)
                        KPIGrid()
                        SectionTitle(title: "Best bets, next 7 days", sub: "ranked by powder score: snowfall + base + fresh snow − wind")
                        let top = Array(store.ranked.prefix(5))
                        if top.isEmpty {
                            Text("No area matches the filters.").foregroundStyle(.secondary).padding(.vertical, 20)
                        }
                        ForEach(Array(top.enumerated()), id: \.element.id) { i, r in
                            NavigationLink(value: r.id) { BetCard(rank: i + 1, resort: r) }.buttonStyle(.plain)
                        }
                        BriefingCard(wp: data.wp)
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 24)
                } else if store.loading {
                    ProgressView("Loading conditions…").padding(.top, 80)
                } else {
                    ContentUnavailableView("No data yet", systemImage: "snowflake", description: Text(store.message ?? "Pull down to load the conditions."))
                        .padding(.top, 60)
                }
            }
            .background(Theme.ground)
            .refreshable { await store.refresh(manual: true) }
            .navigationTitle("Powder HQ")
            .toolbar { UpdatedButton() }
            .navigationDestination(for: String.self) { DetailView(id: $0) }
        }
    }
}

/// The "Updated" stamp doubles as the refresh button.
struct UpdatedButton: ToolbarContent {
    @EnvironmentObject var store: Store
    var body: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) { FilterMenu() }
        ToolbarItem(placement: .topBarTrailing) {
            Button { Task { await store.refresh(manual: true) } } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                        .symbolEffect(.pulse, isActive: store.loading)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Updated").font(.system(size: 9)).foregroundStyle(.secondary)
                        Text(store.data.map { Day.stamp($0.updated) } ?? "–").font(.caption.weight(.semibold))
                    }
                }
            }
            .disabled(store.loading)
            .accessibilityLabel("Update now")
        }
    }
}

// MARK: - Powder alert

struct AlertBadge: View {
    @EnvironmentObject var store: Store
    @Binding var showText: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flash = false

    var body: some View {
        let wp = store.data?.wp ?? WePowder(nil)
        let on = store.alertOn, n = wp.alertNumber, big = store.alertAreas.count
        Button { withAnimation(.snappy) { showText.toggle() } } label: {
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(on ? "POWDER ALERT" : "NO POWDER ALERT").font(.signage(15)).tracking(1.2)
                    if on && wp.alert && n > 0 {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("#\(n)").font(.signage(38))
                            Text("\(ordinal(n)) of the season").font(.footnote.weight(.semibold))
                        }
                    } else if on {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("\(big)").font(.signage(38))
                            Text(big == 1 ? "area over the threshold" : "areas over the threshold").font(.footnote.weight(.semibold))
                        }
                    } else {
                        Text(n > 0 ? "\(n) PowderAlert\(n > 1 ? "s" : "") this season so far" : "None this season yet").font(.footnote)
                    }
                }
                Spacer()
                Image(systemName: showText ? "chevron.up" : "chevron.down").font(.footnote.weight(.bold))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(on ? Color.white : Color.secondary)
            .background(on ? Theme.alert : Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .brightness(on && flash ? 0.14 : 0)
            .shadow(color: on && flash ? Theme.alert.opacity(0.6) : .clear, radius: 10)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows or hides the alert details")
        .onAppear { startFlash(on) }
        .onChange(of: on) { _, v in startFlash(v) }
    }

    private func startFlash(_ on: Bool) {
        guard on, !reduceMotion else { flash = false; return }
        withAnimation(.easeInOut(duration: 0.65).repeatForever(autoreverses: true)) { flash = true }
    }
}

func ordinal(_ n: Int) -> String {
    let s = (n % 100 > 10 && n % 100 < 14) ? "th" : ([1: "st", 2: "nd", 3: "rd"][n % 10] ?? "th")
    return "\(n)\(s)"
}

struct AlertText: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let wp = store.data?.wp ?? WePowder(nil)
        let big = store.alertAreas
        Card {
            if wp.alert, let t = wp.title {
                if let u = wp.url, let url = URL(string: u), u.hasPrefix("https://wepowder.com/") {
                    Link(destination: url) { Label(t, systemImage: "arrow.up.right.square") }.font(.subheadline.weight(.semibold))
                } else {
                    Text(t).font(.subheadline.weight(.semibold))
                }
                if let d = wp.date { Text("wePowder, \(Day.shortDate(d))").font(.caption).foregroundStyle(.secondary) }
            }
            if big.isEmpty {
                Text("No area is forecast 30 cm in 48 h or 60 cm in 7 days at the peak.").font(.footnote)
            } else {
                Text("\(big.count) area\(big.count > 1 ? "s" : "") forecast 30 cm in 48 h or 60 cm in 7 days at the peak:").font(.footnote)
                Text(big.prefix(8).map { "\($0.shortName) \(Int(store.derived[$0.id]!.s7.rounded())) cm" }.joined(separator: " · "))
                    .font(.footnote.weight(.semibold))
            }
        }
    }
}

// MARK: - Snow line strip

struct SnowLineStrip: View {
    let days: [String]
    let line: [Double?]
    var body: some View {
        let ok = line.compactMap { $0 }
        let lo = min(500, ok.min() ?? 500), hi = max(3000, ok.max() ?? 3000)
        Card {
            HStack(alignment: .firstTextBaseline) {
                Text("SNOW LINE, 14 DAYS").font(.signage(15))
                Spacer()
                if let m = ok.prefix(7).min() { Text("lowest this week \(Int(m)) m").font(.caption).foregroundStyle(.secondary) }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .bottom, spacing: 6) {
                    ForEach(Array(days.prefix(14).enumerated()), id: \.offset) { i, d in
                        let x = at(line, i)
                        VStack(spacing: 3) {
                            Text(Day.weekday(d)).font(.caption2.weight(.semibold)).foregroundStyle(Day.isWeekend(d) ? Theme.accent : .primary)
                            Text(Day.dayNum(d)).font(.caption2).foregroundStyle(.secondary)
                            ZStack(alignment: .bottom) {
                                RoundedRectangle(cornerRadius: 3).fill(Theme.track).frame(width: 14, height: 40)
                                if let x {
                                    RoundedRectangle(cornerRadius: 3).fill(Theme.q[Theme.qSnowLine(x)])
                                        .frame(width: 14, height: max(4, 40 * (x - lo) / (hi - lo)))
                                }
                            }
                            Text(x.map { "\(Int($0))" } ?? "–").font(.signage(13)).monospacedDigit()
                        }
                        .frame(width: 40)
                        .opacity(i >= 7 ? 0.55 : 1)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(Day.long(d)): snow line \(x.map { "\(Int($0)) metres" } ?? "unknown")")
                    }
                }
            }
            HStack(spacing: 6) {
                Text("low (more snow)").font(.caption2).foregroundStyle(.secondary)
                HStack(spacing: 0) { ForEach([7, 6, 5, 4, 3, 2], id: \.self) { Theme.q[$0].frame(width: 16, height: 8) } }
                Text("high · 1000 → 2000 m+ · days 8–14 less certain").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - KPI tiles

struct KPIGrid: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let rs = store.resorts, v = store.derived
        let most = rs.max { v[$0.id]!.fall < v[$1.id]!.fall }
        let measured = rs.filter { store.area($0.id)?.imis?.hn != nil }.max { (store.area($0.id)!.imis!.hn!) < (store.area($1.id)!.imis!.hn!) }
        let bestRide = rs.max { v[$0.id]!.rideMax < v[$1.id]!.rideMax }
        let avs = rs.compactMap { store.area($0.id)?.av }
        let avMax = avs.max { ($0.level, $0.sub == "+" ? 1 : 0) < ($1.level, $1.sub == "+" ? 1 : 0) }
        let sl = store.data?.snowLine ?? []
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            KPI(label: "Snow line today", value: at(sl, 0).map { "\(Int($0))" } ?? "–", unit: "m",
                note: at(sl, 1).map { "tomorrow \(Int($0)) m" } ?? "")
            KPI(label: "Most snow, 7 days", value: most.map { "\(Int(v[$0.id]!.fall.rounded()))" } ?? "–", unit: "cm",
                note: most.map { "\($0.shortName), \($0.top) m" } ?? "", id: most?.id)
            KPI(label: "Measured, 24 h", value: measured.flatMap { store.area($0.id)?.imis?.hn }.map { "\(Int($0))" } ?? "–", unit: "cm new",
                note: measured.flatMap { r in store.area(r.id)?.imis.map { "\($0.label), near \(r.shortName)" } } ?? "no station data", id: measured?.id)
            KPI(label: "Best ride day", value: bestRide.map { "\(v[$0.id]!.rideMax)" } ?? "–", unit: "/ 100",
                note: bestRide.map { "\($0.shortName), \(Day.label(store.days[v[$0.id]!.best]))" } ?? "", id: bestRide?.id)
            KPI(label: "Avalanche danger", value: avMax?.label ?? "–", unit: avMax?.name ?? "", note: "highest in the Swiss areas (SLF)")
            KPI(label: "Areas open", value: "\(rs.filter { v[$0.id]!.open }.count)", unit: "of \(rs.count)",
                note: store.data?.mpOpen.map { "\($0) of all \(store.data?.mpTotal ?? 0) Magic Pass destinations" } ?? "")
        }
    }
}

struct KPI: View {
    let label: String, value: String, unit: String, note: String
    var id: String? = nil
    var body: some View {
        let content = VStack(alignment: .leading, spacing: 3) {
            Text(label.uppercased()).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.signage(26))
                Text(unit).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            Text(note).font(.caption2).foregroundStyle(.secondary).lineLimit(2)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        if let id { NavigationLink(value: id) { content }.buttonStyle(.plain) } else { content }
    }
}

// MARK: - wePowder briefing

struct BriefingCard: View {
    let wp: WePowder
    var body: some View {
        Card {
            SectionTitle(title: "wePowder briefing", sub: wp.summarisedAt.flatMap(ISO.date).map { "summarised \(Day.stamp($0))" })
            if wp.summary.isEmpty {
                Text("No summary collected yet.").font(.footnote).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(wp.summary, id: \.self) { s in
                        HStack(alignment: .firstTextBaseline, spacing: 8) { Text("•"); Text(s) }.font(.subheadline)
                    }
                }
            }
            if !wp.posts.isEmpty {
                Text("LATEST POSTS").font(.caption2.weight(.semibold)).foregroundStyle(.secondary).padding(.top, 4)
                ForEach(wp.posts.prefix(5)) { p in
                    if let url = URL(string: p.id), p.id.hasPrefix("https://wepowder.com/") {
                        Link(destination: url) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(Day.shortDate(p.date)).foregroundStyle(.secondary).frame(width: 52, alignment: .leading)
                                Text(p.title).multilineTextAlignment(.leading)
                            }.font(.footnote)
                        }
                    }
                }
            }
        }
    }
}
