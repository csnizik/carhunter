import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        TabView {
            WatchlistTab().tabItem { Text("Watchlist") }
            LocationsTab().tabItem { Text("Locations") }
            ScheduleTab().tabItem { Text("Schedule") }
            APITab().tabItem { Text("API") }
            GeneralTab().tabItem { Text("General") }
        }
        .padding()
        .frame(minWidth: 620, minHeight: 500)
        .environmentObject(state)
    }
}

/// TextField bound to an optional Int; empty string means nil.
struct OptionalIntField: View {
    let title: String
    @Binding var value: Int?
    let width: CGFloat

    var body: some View {
        TextField(title, text: Binding(
            get: { value.map(String.init) ?? "" },
            set: { value = Int($0.trimmingCharacters(in: .whitespaces)) }
        ))
        .frame(width: width)
        .textFieldStyle(.roundedBorder)
    }
}

// MARK: - Watchlist

struct WatchlistTab: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Any year, make, model. Empty year fields mean any year. Trim is a substring match (e.g. XLE). Cylinders lets you pin a V6 (6).")
                .font(.caption).foregroundColor(.secondary)
            List {
                ForEach($state.config.watchlist) { $item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Toggle("", isOn: $item.enabled).labelsHidden()
                            TextField("Make", text: $item.make)
                                .frame(width: 110).textFieldStyle(.roundedBorder)
                            TextField("Model", text: $item.model)
                                .frame(width: 130).textFieldStyle(.roundedBorder)
                            TextField("Trim contains", text: $item.trimContains)
                                .frame(width: 110).textFieldStyle(.roundedBorder)
                            Spacer()
                            Button(role: .destructive) {
                                state.config.watchlist.removeAll { $0.id == item.id }
                            } label: { Image(systemName: "trash") }
                        }
                        HStack {
                            OptionalIntField(title: "Year min", value: $item.yearMin, width: 70)
                            OptionalIntField(title: "Year max", value: $item.yearMax, width: 70)
                            OptionalIntField(title: "Cyl", value: $item.cylinders, width: 50)
                            OptionalIntField(title: "Max miles", value: $item.maxMiles, width: 90)
                            OptionalIntField(title: "Max price", value: $item.maxPrice, width: 90)
                            Toggle("1-owner", isOn: $item.requireOneOwner)
                            Toggle("Clean title", isOn: $item.requireCleanTitle)
                        }
                        .font(.caption)
                    }
                    .padding(.vertical, 4)
                }
            }
            HStack {
                Button("Add Vehicle") {
                    state.config.watchlist.append(WatchItem())
                }
                Spacer()
                Button("Save") { state.saveConfig() }
                    .keyboardShortcut("s")
            }
        }
        .padding(.top, 8)
        .onDisappear { state.saveConfig() }
    }
}

// MARK: - Locations

struct LocationsTab: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Each location is a ZIP code plus a radius in miles. The free MarketCheck tier caps radius at 100 miles.")
                .font(.caption).foregroundColor(.secondary)
            List {
                ForEach($state.config.locations) { $loc in
                    HStack {
                        Toggle("", isOn: $loc.enabled).labelsHidden()
                        TextField("Label", text: $loc.label)
                            .frame(width: 180).textFieldStyle(.roundedBorder)
                        TextField("ZIP", text: $loc.zip)
                            .frame(width: 80).textFieldStyle(.roundedBorder)
                        Stepper(value: $loc.radiusMiles, in: 5...100, step: 5) {
                            Text("\(loc.radiusMiles) mi")
                        }
                        Spacer()
                        Button(role: .destructive) {
                            state.config.locations.removeAll { $0.id == loc.id }
                        } label: { Image(systemName: "trash") }
                    }
                    .padding(.vertical, 2)
                }
            }
            HStack {
                Button("Add Location") {
                    state.config.locations.append(SearchLocation())
                }
                Spacer()
                Button("Save") { state.saveConfig() }
            }
        }
        .padding(.top, 8)
        .onDisappear { state.saveConfig() }
    }
}

// MARK: - Schedule

struct ScheduleTab: View {
    @EnvironmentObject var state: AppState
    @State private var newTime = ""

    var body: some View {
        Form {
            Section {
                Text("Times are 24-hour HH:mm, local time. Searches missed while the Mac was asleep run as soon as it wakes.")
                    .font(.caption).foregroundColor(.secondary)
            }
            Section("Search times") {
                ForEach(state.config.searchTimes.indices, id: \.self) { i in
                    HStack {
                        Text(state.config.searchTimes[i])
                        Spacer()
                        Button(role: .destructive) {
                            state.config.searchTimes.remove(at: i)
                            state.saveConfig()
                        } label: { Image(systemName: "trash") }
                        .disabled(state.config.searchTimes.count <= 1)
                    }
                }
                HStack {
                    TextField("Add time (e.g. 12:00)", text: $newTime)
                        .frame(width: 140).textFieldStyle(.roundedBorder)
                    Button("Add") {
                        let t = newTime.trimmingCharacters(in: .whitespaces)
                        if t.range(of: #"^([01]?\d|2[0-3]):[0-5]\d$"#, options: .regularExpression) != nil {
                            state.config.searchTimes.append(t)
                            state.config.searchTimes.sort()
                            newTime = ""
                            state.saveConfig()
                        }
                    }
                }
            }
            Section("Daily report") {
                TextField("Report time (HH:mm)", text: Binding(
                    get: { state.config.reportTime },
                    set: { state.config.reportTime = $0 }
                ))
                .frame(width: 140).textFieldStyle(.roundedBorder)
                HStack {
                    Text("Great-deal badge threshold")
                    Slider(value: $state.config.dealThresholdPct, in: 0...25, step: 1)
                        .frame(width: 200)
                    Text(String(format: "%.0f%% below median", state.config.dealThresholdPct))
                }
            }
        }
        .padding(.top, 8)
        .onDisappear { state.saveConfig() }
    }
}

// MARK: - API

struct APITab: View {
    @EnvironmentObject var state: AppState
    @State private var keyField = ""
    @State private var message = ""

    var body: some View {
        Form {
            Section("MarketCheck API key") {
                Text("Get a free key at developers.marketcheck.com/sign-up (500 calls/month). Stored in your macOS Keychain, never in a file or the repo.")
                    .font(.caption).foregroundColor(.secondary)
                HStack {
                    SecureField(state.hasAPIKey ? "Key is set. Enter a new one to replace it." : "Paste API key",
                                text: $keyField)
                        .textFieldStyle(.roundedBorder)
                    Button("Save Key") {
                        if KeychainStore.writeAPIKey(keyField) {
                            state.hasAPIKey = !keyField.trimmingCharacters(in: .whitespaces).isEmpty
                            message = state.hasAPIKey ? "Key saved to Keychain." : "Key cleared."
                            keyField = ""
                        } else {
                            message = "Keychain write failed."
                        }
                    }
                }
                if !message.isEmpty { Text(message).font(.caption) }
            }
            Section("Usage") {
                Text("API calls this month: \(state.runState.callsThisMonth) / 500 (free tier)")
                Text("Estimated per run: 1 call per enabled vehicle per enabled location, more if a search returns over 50 results, double if private-party is on.")
                    .font(.caption).foregroundColor(.secondary)
            }
            Section("Private-party listings (FSBO)") {
                Toggle("Include private-party searches", isOn: $state.config.includePrivateParty)
                if state.runState.fsboUnavailable {
                    Text("The private-party endpoint rejected this API key (it is premium-billed by MarketCheck and may not be on the free tier). Toggle stays available in case the plan changes.")
                        .font(.caption).foregroundColor(.orange)
                }
                Text("Warning: doubles API usage. At 2 vehicles x 3 locations x 2 runs/day this exceeds the free 500 calls/month.")
                    .font(.caption).foregroundColor(.secondary)
            }
        }
        .padding(.top, 8)
        .onDisappear { state.saveConfig() }
    }
}

// MARK: - General

struct GeneralTab: View {
    @EnvironmentObject var state: AppState
    @State private var loginMessage = ""

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: Binding(
                    get: { state.config.launchAtLogin },
                    set: { newValue in
                        if let err = state.setLaunchAtLogin(newValue) {
                            loginMessage = err
                        } else {
                            loginMessage = ""
                        }
                    }
                ))
                if !loginMessage.isEmpty {
                    Text(loginMessage).font(.caption).foregroundColor(.orange)
                }
            }
            Section("Data") {
                Text("Config and listing history live in ~/Library/Application Support/Carhunter/")
                    .font(.caption).foregroundColor(.secondary)
                Button("Reveal in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([Persistence.directory])
                }
                Button("Reset to seeded defaults", role: .destructive) {
                    state.config = AppConfig.seeded()
                    state.saveConfig()
                }
            }
        }
        .padding(.top, 8)
    }
}
