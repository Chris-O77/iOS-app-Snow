import SwiftUI
import MapKit

/// Snow map: one bubble per area, sized and coloured by centimetres at the peak.
struct MapScreen: View {
    @EnvironmentObject var store: Store
    @State private var metric = Metric.fall
    @State private var day = -1
    @State private var selected: Resort?
    @State private var playing = false
    @State private var position: MapCameraPosition = .region(MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 46.45, longitude: 7.2),
        span: MKCoordinateSpan(latitudeDelta: 1.6, longitudeDelta: 2.6)))

    enum Metric: String, CaseIterable, Identifiable {
        case fall = "Forecast", depth = "Depth now", past = "Last 7 days"
        var id: String { rawValue }
    }

    private var total: Bool { metric != .fall || day < 0 }

    private func value(_ r: Resort) -> Double {
        let v = store.derived[r.id]!
        switch metric {
        case .depth: return v.depth
        case .past: return v.past7[2] ?? 0
        case .fall: return day < 0 ? v.fall : (at(store.area(r.id)!.sfPeak, day) ?? 0)
        }
    }

    var body: some View {
        NavigationStack {
            let top = Set(store.ranked.prefix(5).map(\.id))
            Map(position: $position) {
                ForEach(store.filtered) { r in
                    let val = value(r)
                    let q = max(1, total ? Theme.qTotal(val) : Theme.qDay(val))
                    let size = 16 + val.squareRoot() * (total ? 2.6 : 4.5)
                    Annotation(top.contains(r.id) ? r.shortName : "", coordinate: CLLocationCoordinate2D(latitude: r.lat, longitude: r.lon)) {
                        Button { selected = r } label: {
                            Text("\(Int(val.rounded()))")
                                .font(.signage(11))
                                .foregroundStyle(Theme.qText[q])
                                .frame(width: min(size, 64), height: min(size, 64))
                                .background(Theme.q[q].opacity(val < 1 ? 0.5 : 0.92), in: Circle())
                                .overlay(Circle().stroke(top.contains(r.id) ? Color.primary : Color.white.opacity(0.7), lineWidth: top.contains(r.id) ? 2.5 : 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll))
            .safeAreaInset(edge: .top) { controls }
            .safeAreaInset(edge: .bottom) { legend }
            .sheet(item: $selected) { r in
                NavigationStack {
                    DetailView(id: r.id)
                        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { selected = nil } } }
                }
                .environmentObject(store)
                .presentationDetents([.medium, .large])
            }
            .navigationTitle("Snow map")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { UpdatedButton() }
            .task(id: playing) {
                guard playing else { return }
                if day < 0 || day >= 6 { day = 0 }
                while playing && !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1.1))
                    if playing { withAnimation { day = (day + 1) % 7 } }
                }
            }
        }
    }

    private var controls: some View {
        VStack(spacing: 8) {
            Picker("Show", selection: $metric) { ForEach(Metric.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented)
                .onChange(of: metric) { playing = false }
            if metric == .fall {
                HStack(spacing: 6) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            dayChip("7 days", -1)
                            ForEach(0..<min(7, store.days.count), id: \.self) { dayChip(Day.label(store.days[$0]), $0) }
                        }
                    }
                    Button { playing.toggle() } label: { Image(systemName: playing ? "pause.fill" : "play.fill") }
                        .buttonStyle(.borderedProminent)
                        .accessibilityLabel(playing ? "Pause" : "Play the days")
                }
            }
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal)
    }

    private func dayChip(_ t: String, _ i: Int) -> some View {
        Button { playing = false; day = i } label: {
            Text(t).font(.caption.weight(.semibold))
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(day == i ? Theme.accent : Color(.tertiarySystemFill), in: Capsule())
                .foregroundStyle(day == i ? Color(.systemBackground) : .primary)
        }
        .buttonStyle(.plain)
    }

    private var legend: some View {
        let th = Theme.dailyThresholds.map { total ? $0 * 3 : $0 }
        return HStack(spacing: 8) {
            Text("cm").font(.caption2)
            HStack(spacing: 0) { ForEach(1..<8, id: \.self) { Theme.q[$0].frame(width: 20, height: 8) } }
            Text("\(Int(th[0])) → \(Int(th[6]))+").font(.caption2)
            Spacer()
            Text("ring = best bets").font(.caption2).foregroundStyle(.secondary)
        }
        .padding(10)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal)
        .padding(.bottom, 6)
    }
}
