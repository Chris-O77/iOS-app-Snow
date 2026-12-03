import SwiftUI
import UIKit

private func uic(_ hex: UInt32) -> UIColor {
    UIColor(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255, blue: CGFloat(hex & 0xff) / 255, alpha: 1)
}

extension Color {
    /// A colour with separate light and dark mode values.
    static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? uic(dark) : uic(light) })
    }
}

enum Theme {
    static let accent = Color.dyn(0x1c5cab, 0x6da7ec)
    static let alert = Color.dyn(0xd9480f, 0xf76707)
    static let good = Color.dyn(0x0a7a2f, 0x3ecf6e)
    static let warn = Color.dyn(0xa86400, 0xf0b040)
    static let bad = Color.dyn(0xc92f2f, 0xf07070)
    static let card = Color(.secondarySystemGroupedBackground)
    static let ground = Color(.systemGroupedBackground)
    static let track = Color(.tertiarySystemFill)
    static let windLine = Color.primary

    /// Snowfall ramp (same as the web tool's maps): index 0 = none … 7 = most.
    static let q: [Color] = [
        .dyn(0xeef1f6, 0x172232), .dyn(0xcde2fb, 0x12305a), .dyn(0x9ec5f4, 0x184f95), .dyn(0x6da7ec, 0x256abf),
        .dyn(0x3987e5, 0x3987e5), .dyn(0x256abf, 0x6da7ec), .dyn(0x184f95, 0x9ec5f4), .dyn(0x0d366b, 0xcde2fb),
    ]
    static let qText: [Color] = [
        .dyn(0x8793a8, 0x6b7a93), .dyn(0x0d366b, 0xcde2fb), .dyn(0x0d366b, 0xe6f0fd), .dyn(0x06213f, 0xffffff),
        .dyn(0xffffff, 0xffffff), .dyn(0xffffff, 0x06213f), .dyn(0xffffff, 0x06213f), .dyn(0xffffff, 0x06213f),
    ]
    /// Ride-score ramp (teal): 0 = poor … 7 = epic.
    static let r: [Color] = [
        .dyn(0xeef1f6, 0x172232), .dyn(0xd9f2ea, 0x0a3b2d), .dyn(0xb0e3d2, 0x0f5a44), .dyn(0x7fd0b5, 0x167a5c),
        .dyn(0x45b893, 0x1f9a76), .dyn(0x1f9a76, 0x45b893), .dyn(0x0f7a5c, 0x7fd0b5), .dyn(0x075a43, 0xb0e3d2),
    ]
    static let rText: [Color] = [
        .dyn(0x8793a8, 0x6b7a93), .dyn(0x075a43, 0xb0e3d2), .dyn(0x075a43, 0xd9f2ea), .dyn(0x04382a, 0xffffff),
        .dyn(0x04382a, 0xffffff), .dyn(0xffffff, 0x04382a), .dyn(0xffffff, 0x04382a), .dyn(0xffffff, 0x04382a),
    ]
    static let avalanche: [Color] = [Color(uic(0xb8c0cc)), Color(uic(0xccff66)), Color(uic(0xffff00)), Color(uic(0xff9900)), Color(uic(0xff0000)), Color(uic(0xa00000))]
    static let models: [Color] = [.dyn(0x2a78d6, 0x3987e5), .dyn(0xeb6834, 0xd95926), .dyn(0x1baf7a, 0x199e70), .dyn(0xeda100, 0xc98500)]

    static let dailyThresholds: [Double] = [1, 5, 10, 15, 20, 30, 40]
    static func qDay(_ v: Double) -> Int { dailyThresholds.filter { v >= $0 }.count }
    static func qTotal(_ v: Double) -> Int { qDay(v / 3) }
    static func rIndex(_ v: Int) -> Int { v < 8 ? 0 : min(7, 1 + v / 13) }
    /// Snow line: lower = more snow = deeper blue.
    static func qSnowLine(_ m: Double) -> Int {
        var q = 7
        for t in [1000.0, 1250, 1500, 1750, 2000] { if m <= t { return q }; q -= 1 }
        return 2
    }
    static func gust(_ g: Double) -> Color { g < 50 ? good : g < 75 ? warn : bad }
    static func wind(_ w: Double) -> Color { w < 25 ? good : w < 40 ? warn : bad }
}

extension Font {
    /// Condensed signage numbers, like a piste-map panel.
    static func signage(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight).width(.condensed) }
}

// MARK: - Small shared pieces

struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

struct SectionTitle: View {
    let title: String
    var sub: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased()).font(.signage(17)).tracking(0.5)
            if let sub { Text(sub).font(.caption).foregroundStyle(.secondary) }
        }
    }
}

struct StatusPill: View {
    let v: Derived
    var body: some View {
        Text(v.status ?? "?")
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(v.open ? Theme.good.opacity(0.15) : Color(.tertiarySystemFill), in: Capsule())
            .foregroundStyle(v.open ? Theme.good : .secondary)
    }
}

struct AvalancheBadge: View {
    let av: Avalanche?
    var body: some View {
        if let av {
            Text(av.label)
                .font(.signage(13))
                .frame(minWidth: 28)
                .padding(.vertical, 1)
                .background(Theme.avalanche[min(max(av.level, 0), 5)], in: RoundedRectangle(cornerRadius: 4))
                .foregroundStyle(av.level >= 4 ? Color.white : Color.black)
        } else {
            Text("–").foregroundStyle(.secondary)
        }
    }
}

struct RideChip: View {
    let value: Int
    var body: some View {
        let i = Theme.rIndex(value)
        Text("\(value)")
            .font(.signage(12))
            .frame(maxWidth: .infinity, minHeight: 18)
            .background(Theme.r[i], in: RoundedRectangle(cornerRadius: 4))
            .foregroundStyle(Theme.rText[i])
    }
}

struct FavouriteButton: View {
    @EnvironmentObject var store: Store
    let id: String
    var body: some View {
        Button { store.toggleFavourite(id) } label: {
            Image(systemName: store.favourites.contains(id) ? "star.fill" : "star")
                .foregroundStyle(store.favourites.contains(id) ? Color.yellow : Color.secondary)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(store.favourites.contains(id) ? "Remove favourite" : "Add favourite")
    }
}

struct LiftBar: View {
    let v: Derived
    var body: some View {
        HStack(spacing: 6) {
            Text("\(v.lo)/\(v.lt)").monospacedDigit()
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.track)
                    Capsule().fill(v.lo == 0 ? Color.secondary : v.liftShare < 0.5 ? Theme.warn : Theme.good)
                        .frame(width: g.size.width * v.liftShare)
                }
            }
            .frame(width: 40, height: 5)
        }
    }
}
