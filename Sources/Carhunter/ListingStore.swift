import Foundation

/// Owns the persisted set of listings and produces report diffs.
final class ListingStore {
    private(set) var records: [String: ListingRecord]

    init() {
        records = Persistence.load([String: ListingRecord].self, from: "listings.json") ?? [:]
    }

    func save() {
        Persistence.save(records, to: "listings.json")
    }

    /// Merge one search's results. Returns ids seen in this batch.
    func upsert(_ listings: [MCListing], item: WatchItem, location: SearchLocation,
                source: String, at date: Date) -> Set<String> {
        var seen = Set<String>()
        for l in listings {
            guard let id = l.id ?? l.vin else { continue }
            seen.insert(id)
            let title = l.heading ?? [
                l.build?.year.map(String.init),
                l.build?.make,
                l.build?.model,
                l.build?.trim,
            ].compactMap { $0 }.joined(separator: " ")

            if var rec = records[id] {
                rec.lastSeen = date
                rec.active = true
                rec.distance = l.dist ?? rec.distance
                rec.url = l.vdpUrl ?? rec.url
                if let p = l.price, p != rec.price {
                    rec.priceHistory.append(PricePoint(date: date, price: p))
                    rec.price = p
                }
                records[id] = rec
            } else {
                var rec = ListingRecord(
                    id: id, vin: l.vin, title: title,
                    price: l.price, miles: l.miles, url: l.vdpUrl,
                    sellerName: l.dealer?.name, city: l.dealer?.city, state: l.dealer?.state,
                    distance: l.dist, source: source,
                    oneOwner: l.carfaxOneOwner, cleanTitle: l.carfaxCleanTitle,
                    watchKey: item.watchKey, watchLabel: item.label,
                    locationLabel: location.label,
                    firstSeen: date, lastSeen: date)
                if let p = l.price {
                    rec.priceHistory = [PricePoint(date: date, price: p)]
                }
                records[id] = rec
            }
        }
        return seen
    }

    /// After a full run, mark records for a (watchKey, location) pair inactive if not seen.
    func markGone(watchKey: String, locationLabel: String, seenIds: Set<String>, at date: Date) {
        for (id, rec) in records
        where rec.watchKey == watchKey && rec.locationLabel == locationLabel
              && rec.active && !seenIds.contains(id) {
            var r = rec
            r.active = false
            records[id] = r
        }
    }

    /// Drop inactive records not seen for 30 days to keep the file small.
    func prune(now: Date = Date()) {
        let cutoff = now.addingTimeInterval(-30 * 86_400)
        records = records.filter { $0.value.active || $0.value.lastSeen > cutoff }
    }

    // MARK: Reporting

    func buildReport(since: Date?) -> Report {
        var report = Report()
        let all = Array(records.values)
        report.active = all.filter { $0.active }
            .sorted { ($0.price ?? .greatestFiniteMagnitude) < ($1.price ?? .greatestFiniteMagnitude) }

        let sinceDate = since ?? .distantPast
        report.newListings = report.active.filter { $0.firstSeen > sinceDate }
        report.priceDrops = report.active.filter { rec in
            guard let last = rec.priceHistory.last else { return false }
            return last.date > sinceDate && rec.latestDrop != nil
        }
        report.gone = all.filter { !$0.active && $0.lastSeen > sinceDate }
            .sorted { $0.lastSeen > $1.lastSeen }

        // Deal scoring: each active listing vs the median price of its watchKey group.
        let groups = Dictionary(grouping: report.active.filter { $0.price != nil }, by: { $0.watchKey })
        for (_, group) in groups {
            let prices = group.compactMap { $0.price }.sorted()
            guard prices.count >= 2 else { continue }
            let median: Double
            let n = prices.count
            if n % 2 == 0 { median = (prices[n / 2 - 1] + prices[n / 2]) / 2 }
            else { median = prices[n / 2] }
            guard median > 0 else { continue }
            for rec in group {
                guard let p = rec.price else { continue }
                let pct = (median - p) / median * 100
                report.deals[rec.id] = DealInfo(pctBelowMedian: pct, median: median)
            }
        }
        return report
    }
}
