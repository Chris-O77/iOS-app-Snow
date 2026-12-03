import SwiftUI

@main
struct PowderHQApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .tint(Theme.accent)
                .task { await store.refresh() }
                .onChange(of: phase) { _, p in
                    // reload when the app comes back to the foreground and the data is older than 30 minutes
                    if p == .active, let d = store.data?.updated, Date().timeIntervalSince(d) > 1800 {
                        Task { await store.refresh() }
                    }
                }
        }
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            OverviewView().tabItem { Label("Overview", systemImage: "snowflake") }
            PlannerView().tabItem { Label("Planner", systemImage: "calendar") }
            MapScreen().tabItem { Label("Map", systemImage: "map") }
            AreasView().tabItem { Label("Areas", systemImage: "list.bullet") }
            InfoView().tabItem { Label("Info", systemImage: "info.circle") }
        }
    }
}
