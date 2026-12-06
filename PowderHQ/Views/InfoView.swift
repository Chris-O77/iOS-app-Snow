import SwiftUI

/// Home location, data sources, scoring explanation, avalanche scale and all-time high scores.
struct InfoView: View {
    @EnvironmentObject var store: Store
    @State private var customName = ""
    @State private var customLat = ""
    @State private var customLon = ""
    @State private var coordError: String?
    @State private var tokenDraft = ""

    private let sourceNames: [String: (String, String)] = [
        "om": ("Open-Meteo forecast", "https://open-meteo.com"),
        "om3": ("Open-Meteo by altitude", "https://open-meteo.com"),
        "models": ("Weather model comparison", "https://open-meteo.com"),
        "ens": ("ECMWF ensemble", "https://open-meteo.com"),
        "mp": ("Magic Pass", "https://www.magicpass.ch/en/stations"),
        "bf": ("bergfex snow reports", "https://nl.bergfex.com/schweiz/"),
        "wpr": ("wePowder per area", "https://wepowder.com/nl"),
        "wpf": ("wePowder snowfall list", "https://wepowder.com/nl"),
        "wp": ("wePowder headlines", "https://wepowder.com/nl"),
        "slf": ("SLF avalanche bulletin", "https://www.slf.ch/en/avalanche-bulletin-and-snow-situation/"),
        "imis": ("SLF measuring stations", "https://www.slf.ch/en/avalanche-bulletin-and-snow-situation/measured-values/"),
    ]

    var body: some View {
        NavigationStack {
            List {
                homeSection
                accessSection
                Section("All-time high scores") {
                    ForEach(store.data?.hiscore.prefix(10).map { $0 } ?? []) { h in
                        NavigationLink(value: h.id) {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(h.name).font(.subheadline)
                                    if let d = h.date { Text(Day.stamp(d)).font(.caption).foregroundStyle(.secondary) }
                                }
                                Spacer()
                                Text("\(h.score)").font(.signage(20))
                            }
                        }
                    }
                }
                Section("Data sources") {
                    ForEach(store.data?.sources ?? []) { s in
                        HStack {
                            if let n = sourceNames[s.id], let u = URL(string: n.1) { Link(n.0, destination: u) } else { Text(s.id) }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(s.ok ? "fresh" : "stale").font(.caption.weight(.semibold)).foregroundStyle(s.ok ? Theme.good : Theme.warn)
                                if let t = s.time { Text(Day.stamp(t)).font(.caption2).foregroundStyle(.secondary) }
                            }
                        }
                    }
                    Text("The data is collected three times a day (06:07, 11:07, 17:07) and published to GitHub. Pull down on any screen to load the newest version.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Section("How the scores work") {
                    explain("Powder score (weekly ranking)", "Forecast snowfall for 7 days (weather model averaged 50/50 with wePowder; 60% peak + 40% mid-mountain) + 0.3 × current snow depth + 0.5 × wePowder's latest snowfall if it fell in the last 3 days − a wind penalty (0.6 × average gust above 50 km/h + 0.5 × average wind above 20 km/h).")
                    explain("Ride score (per day, 0–100)", "45% fresh snow (35 cm counts as full marks) + 20% base (70 cm) + 20% sunshine + 15% calm air, minus a penalty for rain. Under 15 cm of base caps the day at 20, under 30 cm at 45. Gusts of 80 km/h or more cap it at 55, 95 km/h or more at 35, because lifts go on wind hold.")
                    explain("Powder-day chance", "Share of the 51 ECMWF ensemble runs with 10 cm or more at the peak that day. The range shown with forecasts is the 10th to 90th percentile of those runs.")
                    explain("Powder alert", "On when wePowder published a PowderAlert in the last 4 days, or any area is forecast 30 cm in 48 h or 60 cm in 7 days at the peak.")
                    explain("Snow line", "About the midday freezing level minus 300 m, median over the Swiss areas.")
                }
                Section("Avalanche danger scale") {
                    avalancheRow(1, "Low", "Generally favourable. Triggering mostly only with high extra load on extreme slopes.")
                    avalancheRow(2, "Moderate", "Mostly favourable. Choose your line carefully on the aspects and altitudes the bulletin names.")
                    avalancheRow(3, "Considerable", "Critical, and the level at which most accidents happen. A single rider can trigger an avalanche; remote triggering is possible.")
                    avalancheRow(4, "High", "Very critical. Stay on open pistes and moderately steep terrain; mind run-out zones.")
                    avalancheRow(5, "Very high", "Catastrophic. No off-piste riding; expect closed lifts, pistes and roads.")
                    Text("SLF refines levels 2 to 4 with − (lower end), no sign (middle) and + (upper end). A 3+ is close to level 4. This summary is no substitute for the full bulletin.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Info")
            .navigationDestination(for: String.self) { DetailView(id: $0) }
        }
    }

    private var homeSection: some View {
        Section {
            Picker("City", selection: Binding(
                get: { Home.cities.first { abs($0.lat - store.home.lat) < 0.02 && abs($0.lon - store.home.lon) < 0.02 }?.name ?? "custom" },
                set: { name in if let c = Home.cities.first(where: { $0.name == name }) { store.home = c } })) {
                ForEach(Home.cities, id: \.name) { Text($0.name).tag($0.name) }
                if !Home.cities.contains(where: { abs($0.lat - store.home.lat) < 0.02 && abs($0.lon - store.home.lon) < 0.02 }) {
                    Text("\(store.home.name) (custom)").tag("custom")
                }
            }
            TextField("Or a name, e.g. My place", text: $customName)
            HStack {
                TextField("Latitude, e.g. 52.24", text: $customLat).keyboardType(.numbersAndPunctuation)
                TextField("Longitude, e.g. 4.43", text: $customLon).keyboardType(.numbersAndPunctuation)
            }
            Button("Use these coordinates") {
                let la = Double(customLat.replacingOccurrences(of: ",", with: ".")), lo = Double(customLon.replacingOccurrences(of: ",", with: "."))
                guard let la, let lo, (35...65).contains(la), (-12...30).contains(lo) else {
                    coordError = "Enter a latitude between 35 and 65 and a longitude between -12 and 30."
                    return
                }
                coordError = nil
                store.home = Home(name: customName.isEmpty ? "Home" : String(customName.prefix(40)), lat: la, lon: lo)
            }
            if let coordError { Text(coordError).font(.caption).foregroundStyle(Theme.bad) }
        } header: {
            Text("Home location")
        } footer: {
            Text(store.home.isDefault ? "Drive times are route calculations from \(store.home.name)." :
                    "Drive times from \(store.home.name) are estimates from the straight-line distance, usually within about 15%.")
        }
    }

    private var accessSection: some View {
        Section {
            SecureField("GitHub token (only for a private repository)", text: $tokenDraft)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            HStack {
                Button("Save and update") {
                    store.githubToken = tokenDraft
                    Task { await store.refresh(manual: true) }
                }
                .disabled(tokenDraft.isEmpty)
                Spacer()
                if !store.githubToken.isEmpty {
                    Button("Remove", role: .destructive) { store.githubToken = ""; tokenDraft = "" }
                }
            }
        } header: {
            Text("Data access")
        } footer: {
            Text(store.githubToken.isEmpty
                 ? "The app reads its data from the public GitHub repository. If you make the repository private, create a fine-grained token on GitHub with read-only access to Contents of this repository only, and paste it here."
                 : "A token is saved in the Keychain on this iPhone; the app reads the data through the GitHub API.")
        }
    }

    private func explain(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold))
            Text(text).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private func avalancheRow(_ level: Int, _ name: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(level)").font(.signage(15)).frame(width: 28, height: 22)
                .background(Theme.avalanche[level], in: RoundedRectangle(cornerRadius: 4))
                .foregroundStyle(level >= 4 ? Color.white : Color.black)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.subheadline.weight(.semibold))
                Text(text).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}
