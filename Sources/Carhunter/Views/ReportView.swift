import SwiftUI

struct ReportView: View {
    @EnvironmentObject var state: AppState

    private var report: Report {
        state.currentReport ?? Report()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Carhunter Report").font(.title2).bold()
                    Text(report.summaryLine).foregroundColor(.secondary)
                }
                Spacer()
                Button("Refresh from last search") {
                    state.currentReport = state.store.buildReport(since: state.runState.lastReportSent)
                }
            }
            .padding()
            Divider()
            List {
                if !report.newListings.isEmpty {
                    Section("New since last report") {
                        ForEach(report.newListings) { rec in
                            ListingRow(rec: rec, deal: report.deals[rec.id],
                                       threshold: state.config.dealThresholdPct)
                        }
                    }
                }
                if !report.priceDrops.isEmpty {
                    Section("Price drops") {
                        ForEach(report.priceDrops) { rec in
                            ListingRow(rec: rec, deal: report.deals[rec.id],
                                       threshold: state.config.dealThresholdPct)
                        }
                    }
                }
                Section("All active (\(report.active.count))") {
                    if report.active.isEmpty {
                        Text("No active listings match the watchlist. Run a search or loosen the filters.")
                            .foregroundColor(.secondary)
                    }
                    ForEach(report.active) { rec in
                        ListingRow(rec: rec, deal: report.deals[rec.id],
                                   threshold: state.config.dealThresholdPct)
                    }
                }
                if !report.gone.isEmpty {
                    Section("No longer listed") {
                        ForEach(report.gone) { rec in
                            ListingRow(rec: rec, deal: nil, threshold: 100)
                        }
                    }
                }
            }
        }
        .frame(minWidth: 700, minHeight: 480)
    }
}

struct ListingRow: View {
    let rec: ListingRecord
    let deal: DealInfo?
    let threshold: Double

    private func money(_ v: Double?) -> String {
        guard let v else { return "-" }
        return String(format: "$%.0f", v)
    }

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(rec.title).bold()
                    if rec.source == "private" {
                        Text("PRIVATE").font(.caption2).padding(2)
                            .background(Color.orange.opacity(0.3)).cornerRadius(3)
                    }
                    if let d = deal, d.pctBelowMedian >= threshold {
                        Text(String(format: "%.0f%% below median", d.pctBelowMedian))
                            .font(.caption2).padding(2)
                            .background(Color.green.opacity(0.3)).cornerRadius(3)
                    }
                    if let drop = rec.latestDrop {
                        Text(String(format: "dropped $%.0f", drop))
                            .font(.caption2).padding(2)
                            .background(Color.blue.opacity(0.3)).cornerRadius(3)
                    }
                }
                Text([
                    money(rec.price),
                    rec.miles.map { String(format: "%.0f mi", $0) },
                    rec.sellerName,
                    [rec.city, rec.state].compactMap { $0 }.joined(separator: ", "),
                    rec.distance.map { String(format: "%.0f mi away", $0) },
                    rec.locationLabel,
                ].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " | "))
                .font(.caption)
                .foregroundColor(.secondary)
                HStack(spacing: 8) {
                    Text("First seen \(rec.firstSeen.formatted(date: .abbreviated, time: .omitted))")
                        .font(.caption2).foregroundColor(.secondary)
                    if rec.oneOwner == true {
                        Text("1-owner").font(.caption2).foregroundColor(.secondary)
                    }
                    if rec.cleanTitle == true {
                        Text("clean title").font(.caption2).foregroundColor(.secondary)
                    }
                }
            }
            Spacer()
            if let urlString = rec.url, let url = URL(string: urlString) {
                Link("View", destination: url)
            }
        }
        .padding(.vertical, 2)
    }
}
