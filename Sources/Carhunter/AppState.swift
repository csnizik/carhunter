import Foundation
import SwiftUI
import ServiceManagement

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    enum Status: Equatable {
        case idle
        case running
        case error(String)

        var menuIcon: String {
            switch self {
            case .idle: return "car.fill"
            case .running: return "arrow.triangle.2.circlepath"
            case .error: return "exclamationmark.triangle.fill"
            }
        }
    }

    @Published var config: AppConfig
    @Published var runState: RunState
    @Published var status: Status = .idle
    @Published var currentReport: Report?
    @Published var hasAPIKey: Bool

    let store = ListingStore()
    private var timer: Timer?

    private init() {
        config = Persistence.load(AppConfig.self, from: "config.json") ?? AppConfig.seeded()
        runState = Persistence.load(RunState.self, from: "state.json") ?? RunState()
        hasAPIKey = KeychainStore.readAPIKey() != nil
        currentReport = store.buildReport(since: runState.lastReportSent)
    }

    func saveConfig() {
        Persistence.save(config, to: "config.json")
    }

    private func saveState() {
        Persistence.save(runState, to: "state.json")
    }

    // MARK: - Scheduling

    func startScheduler() {
        timer?.invalidate()
        let t = Timer(timeInterval: 30, repeats: true) { _ in
            Task { @MainActor in
                await AppState.shared.tick()
            }
        }
        t.tolerance = 10
        RunLoop.main.add(t, forMode: .common)
        timer = t
        Task { await tick() }
    }

    private func parseTime(_ hhmm: String) -> (Int, Int)? {
        let parts = hhmm.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]),
              (0...23).contains(h), (0...59).contains(m) else { return nil }
        return (h, m)
    }

    /// Most recent occurrence of a local HH:mm at or before `now`.
    private func lastOccurrence(of hhmm: String, before now: Date) -> Date? {
        guard let (h, m) = parseTime(hhmm) else { return nil }
        let cal = Calendar.current
        var comps = cal.dateComponents([.year, .month, .day], from: now)
        comps.hour = h
        comps.minute = m
        guard let today = cal.date(from: comps) else { return nil }
        return today <= now ? today : cal.date(byAdding: .day, value: -1, to: today)
    }

    private func tick() async {
        let now = Date()
        // Search: fire if any scheduled time has passed since the last completed search.
        if status != .running {
            let lastRun = runState.lastSearchCompleted ?? .distantPast
            let due = config.searchTimes
                .compactMap { lastOccurrence(of: $0, before: now) }
                .contains { $0 > lastRun }
            if due {
                await runSearch()
            }
        }
        // Report: fire once per scheduled occurrence.
        let lastReport = runState.lastReportSent ?? .distantPast
        if let occ = lastOccurrence(of: config.reportTime, before: now), occ > lastReport {
            await sendReport()
        }
    }

    var nextSearchDescription: String {
        let now = Date()
        let cal = Calendar.current
        let upcoming: [Date] = config.searchTimes.compactMap { t in
            guard let (h, m) = parseTime(t) else { return nil }
            return cal.nextDate(after: now, matching: DateComponents(hour: h, minute: m),
                                matchingPolicy: .nextTime)
        }
        guard let next = upcoming.min() else { return "no schedule set" }
        let f = DateFormatter()
        f.dateFormat = "EEE h:mm a"
        return f.string(from: next)
    }

    // MARK: - Search

    func runSearch() async {
        guard let key = KeychainStore.readAPIKey(), !key.isEmpty else {
            status = .error("No API key. Add one in Settings.")
            hasAPIKey = false
            return
        }
        hasAPIKey = true
        guard status != .running else { return }
        status = .running
        let client = MarketCheckClient(apiKey: key)
        let started = Date()
        var callCount = 0
        var firstError: String?

        for item in config.watchlist where item.enabled {
            for loc in config.locations where loc.enabled {
                var seen = Set<String>()
                do {
                    let result = try await client.search(item: item, location: loc, privateParty: false)
                    callCount += result.apiCallsUsed
                    seen.formUnion(store.upsert(result.listings, item: item, location: loc,
                                                source: "dealer", at: started))
                } catch {
                    firstError = firstError ?? error.localizedDescription
                    continue // skip markGone when the search itself failed
                }
                if config.includePrivateParty && !runState.fsboUnavailable {
                    do {
                        let result = try await client.search(item: item, location: loc, privateParty: true)
                        callCount += result.apiCallsUsed
                        seen.formUnion(store.upsert(result.listings, item: item, location: loc,
                                                    source: "private", at: started))
                    } catch let e as MarketCheckError where e.statusCode == 401 || e.statusCode == 402 || e.statusCode == 403 {
                        runState.fsboUnavailable = true
                        firstError = firstError ?? "Private-party endpoint not available on this API plan; disabled."
                    } catch {
                        firstError = firstError ?? error.localizedDescription
                    }
                }
                store.markGone(watchKey: item.watchKey, locationLabel: loc.label,
                               seenIds: seen, at: started)
            }
        }

        store.prune()
        store.save()
        let month = RunState.monthKey()
        runState.apiCallsByMonth[month] = (runState.apiCallsByMonth[month] ?? 0) + callCount
        runState.lastSearchCompleted = Date()
        runState.lastError = firstError
        saveState()
        currentReport = store.buildReport(since: runState.lastReportSent)
        if let firstError {
            status = .error(firstError)
        } else {
            status = .idle
        }
    }

    // MARK: - Report

    func sendReport() async {
        let report = store.buildReport(since: runState.lastReportSent)
        currentReport = report
        runState.lastReportSent = Date()
        saveState()
        let title = report.newListings.isEmpty
            ? "Carhunter: nothing new"
            : "Carhunter: \(report.newListings.count) new listing\(report.newListings.count == 1 ? "" : "s")"
        var body = report.summaryLine
        if let best = report.active.first(where: { rec in
            guard let d = report.deals[rec.id] else { return false }
            return d.pctBelowMedian >= config.dealThresholdPct
        }), let price = best.price {
            body += String(format: ". Best: %@ at $%.0f", best.title, price)
        }
        Notifier.shared.post(title: title, body: body)
    }

    // MARK: - Launch at login

    func setLaunchAtLogin(_ enabled: Bool) -> String? {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            config.launchAtLogin = enabled
            saveConfig()
            return nil
        } catch {
            return "Launch at login failed: \(error.localizedDescription). " +
                   "The app must be in /Applications and built as a .app bundle."
        }
    }
}
