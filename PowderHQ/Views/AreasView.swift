import SwiftUI

/// All areas: searchable, sortable list, with the shared filters.
struct AreasView: View {
    @EnvironmentObject var store: Store
    @State private var query = ""
    @State private var sort = Sort.score

    enum Sort: String, CaseIterable, Identifiable {
        case score = "Powder score", fall = "Snow next 7 days", depth = "Snow depth", ride = "Best ride day",
             lifts = "Lifts open", drive = "Drive time", name = "Name"
        var id: String { rawValue }
    }

    private var rows: [Resort] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let list = store.filtered.filter { q.isEmpty || "\($0.name) \($0.canton) \($0.region)".lowercased().contains(q) }
        let v = store.derived
        switch sort {
        case .score: return list.sorted { v[$0.id]!.score > v[$1.id]!.score }
        case .fall: return list.sorted { v[$0.id]!.fall > v[$1.id]!.fall }
        case .depth: return list.sorted { v[$0.id]!.depth > v[$1.id]!.depth }
        case .ride: return list.sorted { v[$0.id]!.rideMax > v[$1.id]!.rideMax }
        case .lifts: return list.sorted { v[$0.id]!.liftShare > v[$1.id]!.liftShare }
        case .drive: return list.sorted { store.travel($0).minutes < store.travel($1).minutes }
        case .name: return list.sorted { $0.name < $1.name }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(rows) { r in NavigationLink(value: r.id) { AreaRow(resort: r) } }
                } header: {
                    Text("\(rows.count) of \(store.resorts.count) areas · sorted by \(sort.rawValue.lowercased())")
                }
            }
            .overlay { if rows.isEmpty && store.data != nil { ContentUnavailableView("No area matches", systemImage: "line.3.horizontal.decrease.circle", description: Text("Change the search or the filters.")) } }
            .searchable(text: $query, prompt: "Search area or canton")
            .refreshable { await store.refresh(manual: true) }
            .navigationTitle("All areas")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("Sort by", selection: $sort) { ForEach(Sort.allCases) { Text($0.rawValue).tag($0) } }
                    } label: { Label("Sort", systemImage: "arrow.up.arrow.down") }
                }
                ToolbarItem(placement: .topBarTrailing) { FilterMenu() }
            }
            .navigationDestination(for: String.self) { DetailView(id: $0) }
        }
    }
}

struct AreaRow: View {
    @EnvironmentObject var store: Store
    let resort: Resort
    var body: some View {
        let v = store.derived[resort.id]!
        let x = store.area(resort.id)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text("\(v.rank)").font(.signage(13)).foregroundStyle(.tertiary)
                    Text(resort.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    if store.favourites.contains(resort.id) { Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow) }
                }
                HStack(spacing: 8) {
                    StatusPill(v: v)
                    Text("\(v.lo)/\(v.lt) lifts").font(.caption).foregroundStyle(.secondary)
                    AvalancheBadge(av: x?.av).font(.caption)
                    Text((store.travel(resort).estimate ? "≈ " : "") + TravelCalc.hm(store.travel(resort).minutes)).font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 1) {
                Text("\(Int(v.fall.rounded())) cm").font(.signage(17)).foregroundStyle(Theme.accent)
                Text("score \(Int(v.score.rounded()))").font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Shared filters, used from the toolbar of the list and the overview.
struct FilterMenu: View {
    @EnvironmentObject var store: Store
    var body: some View {
        Menu {
            Toggle("Open now", isOn: $store.openOnly)
            Toggle("Open 50%+ (half the lifts)", isOn: $store.halfOpen)
            Toggle("Train to the lift", isOn: $store.trainOnly)
            Toggle("Favourites only", isOn: $store.favouritesOnly)
            Picker("Minimum piste", selection: $store.minKm) {
                Text("Any size").tag(0.0)
                ForEach([20.0, 30, 40, 60, 100], id: \.self) { Text("\(Int($0)) km or more").tag($0) }
            }
            if store.activeFilterCount > 0 {
                Button("Clear filters", role: .destructive) {
                    store.openOnly = false; store.halfOpen = false; store.trainOnly = false; store.favouritesOnly = false; store.minKm = 0
                }
            }
        } label: {
            Label("Filters", systemImage: store.activeFilterCount > 0 ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
    }
}
