import Foundation

// MARK: - Watchlist

struct WatchItem: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var enabled: Bool = true
    var yearMin: Int? = nil
    var yearMax: Int? = nil
    var make: String = ""
    var model: String = ""
    var trimContains: String = ""
    var cylinders: Int? = nil
    var maxMiles: Int? = nil
    var maxPrice: Int? = nil
    var requireOneOwner: Bool = true
    var requireCleanTitle: Bool = true

    var label: String {
        var parts: [String] = []
        if let a = yearMin, let b = yearMax, a != b { parts.append("\(a)-\(b)") }
        else if let a = yearMin { parts.append("\(a)") }
        parts.append(make)
        parts.append(model)
        if !trimContains.isEmpty { parts.append(trimContains) }
        if let c = cylinders { parts.append("\(c)cyl") }
        return parts.filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Stable key used to group listings for deal scoring.
    var watchKey: String {
        "\(yearMin.map(String.init) ?? "any")|\(yearMax.map(String.init) ?? "any")|\(make.lowercased())|\(model.lowercased())|\(cylinders.map(String.init) ?? "any")"
    }
}

struct SearchLocation: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var enabled: Bool = true
    var label: String = ""
    var zip: String = ""
    var radiusMiles: Int = 30
}

// MARK: - App configuration

struct AppConfig: Codable {
    var watchlist: [WatchItem] = []
    var locations: [SearchLocation] = []
    /// Local times, "HH:mm" 24h.
    var searchTimes: [String] = ["06:30", "18:30"]
    var reportTime: String = "08:00"
    /// Percent below the comparable median that earns a "great deal" badge.
    var dealThresholdPct: Double = 8
    /// FSBO endpoint is premium-billed by MarketCheck; off by default.
    var includePrivateParty: Bool = false
    var launchAtLogin: Bool = false

    static func seeded() -> AppConfig {
        var c = AppConfig()
        c.watchlist = [
            WatchItem(yearMin: 2018, yearMax: 2018, make: "Toyota", model: "Avalon",
                      maxMiles: 50_000, maxPrice: 22_500),
            WatchItem(yearMin: 2018, yearMax: 2018, make: "Toyota", model: "Highlander",
                      cylinders: 6, maxMiles: 50_000, maxPrice: 22_500),
        ]
        c.locations = [
            SearchLocation(label: "Mandeville, LA", zip: "70448", radiusMiles: 30),
            SearchLocation(label: "Gulfport, MS", zip: "39501", radiusMiles: 30),
            SearchLocation(label: "Mobile, AL", zip: "36602", radiusMiles: 30),
        ]
        return c
    }
}

// MARK: - Persistent run state

struct RunState: Codable {
    var lastSearchCompleted: Date? = nil
    var lastReportSent: Date? = nil
    /// "yyyy-MM" -> API calls used that month.
    var apiCallsByMonth: [String: Int] = [:]
    var lastError: String? = nil
    var fsboUnavailable: Bool = false

    static func monthKey(for date: Date = Date()) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM"
        return f.string(from: date)
    }

    var callsThisMonth: Int { apiCallsByMonth[RunState.monthKey()] ?? 0 }
}

// MARK: - Stored listings

struct PricePoint: Codable, Hashable {
    var date: Date
    var price: Double
}

struct ListingRecord: Codable, Identifiable, Hashable {
    var id: String            // MarketCheck listing id (falls back to VIN)
    var vin: String?
    var title: String
    var price: Double?
    var miles: Double?
    var url: String?
    var sellerName: String?
    var city: String?
    var state: String?
    var distance: Double?
    var source: String        // "dealer" or "private"
    var oneOwner: Bool?
    var cleanTitle: Bool?
    var watchKey: String
    var watchLabel: String
    var locationLabel: String
    var firstSeen: Date
    var lastSeen: Date
    var active: Bool = true
    var priceHistory: [PricePoint] = []

    var latestDrop: Double? {
        guard priceHistory.count >= 2 else { return nil }
        let last = priceHistory[priceHistory.count - 1].price
        let prev = priceHistory[priceHistory.count - 2].price
        return prev > last ? prev - last : nil
    }
}

// MARK: - Report

struct DealInfo: Hashable {
    var pctBelowMedian: Double
    var median: Double
}

struct Report {
    var generated: Date = Date()
    var newListings: [ListingRecord] = []
    var priceDrops: [ListingRecord] = []
    var gone: [ListingRecord] = []
    var active: [ListingRecord] = []
    var deals: [String: DealInfo] = [:]   // listing id -> deal info

    var summaryLine: String {
        var bits: [String] = []
        bits.append("\(newListings.count) new")
        if !priceDrops.isEmpty { bits.append("\(priceDrops.count) price drop\(priceDrops.count == 1 ? "" : "s")") }
        if !gone.isEmpty { bits.append("\(gone.count) gone") }
        bits.append("\(active.count) active")
        return bits.joined(separator: ", ")
    }
}
