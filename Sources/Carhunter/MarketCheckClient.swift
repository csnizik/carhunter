import Foundation

struct MarketCheckError: Error, LocalizedError {
    var message: String
    var statusCode: Int?
    var errorDescription: String? { message }
}

/// One decoded listing from MarketCheck. Every field is optional / tolerant:
/// the API mixes numbers and strings across sources.
struct MCListing: Decodable {
    var id: String?
    var vin: String?
    var heading: String?
    var price: Double?
    var miles: Double?
    var vdpUrl: String?
    var carfaxOneOwner: Bool?
    var carfaxCleanTitle: Bool?
    var dist: Double?
    var sellerType: String?
    var source: String?
    var dealer: MCDealer?
    var build: MCBuild?

    struct MCDealer: Decodable {
        var name: String?
        var city: String?
        var state: String?
    }

    struct MCBuild: Decodable {
        var year: Int?
        var make: String?
        var model: String?
        var trim: String?
        var cylinders: Int?
    }

    enum CodingKeys: String, CodingKey {
        case id, vin, heading, price, miles, dist, dealer, build, source
        case vdpUrl = "vdp_url"
        case carfaxOneOwner = "carfax_1_owner"
        case carfaxCleanTitle = "carfax_clean_title"
        case sellerType = "seller_type"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try? c.decodeIfPresent(String.self, forKey: .id)
        vin = try? c.decodeIfPresent(String.self, forKey: .vin)
        heading = try? c.decodeIfPresent(String.self, forKey: .heading)
        price = Self.flexibleDouble(c, .price)
        miles = Self.flexibleDouble(c, .miles)
        vdpUrl = try? c.decodeIfPresent(String.self, forKey: .vdpUrl)
        carfaxOneOwner = try? c.decodeIfPresent(Bool.self, forKey: .carfaxOneOwner)
        carfaxCleanTitle = try? c.decodeIfPresent(Bool.self, forKey: .carfaxCleanTitle)
        dist = Self.flexibleDouble(c, .dist)
        sellerType = try? c.decodeIfPresent(String.self, forKey: .sellerType)
        source = try? c.decodeIfPresent(String.self, forKey: .source)
        dealer = try? c.decodeIfPresent(MCDealer.self, forKey: .dealer)
        build = try? c.decodeIfPresent(MCBuild.self, forKey: .build)
    }

    private static func flexibleDouble(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Double? {
        if let d = try? c.decodeIfPresent(Double.self, forKey: key) { return d }
        if let i = try? c.decodeIfPresent(Int.self, forKey: key) { return Double(i) }
        if let s = try? c.decodeIfPresent(String.self, forKey: key) { return Double(s) }
        return nil
    }
}

struct MCSearchResponse: Decodable {
    var numFound: Int?
    var listings: [MCListing]?

    enum CodingKeys: String, CodingKey {
        case listings
        case numFound = "num_found"
    }
}

struct MCSearchResult {
    var listings: [MCListing]
    var numFound: Int
    var apiCallsUsed: Int
}

struct MarketCheckClient {
    var apiKey: String
    private let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 30
        return URLSession(configuration: cfg)
    }()

    private static let dealerBase = "https://api.marketcheck.com/v2/search/car/active"
    private static let fsboBase = "https://api.marketcheck.com/v2/search/car/fsbo/active"

    /// Search one watch item at one location. Paginates up to `maxPages` pages of 50.
    func search(item: WatchItem, location: SearchLocation, privateParty: Bool, maxPages: Int = 3) async throws -> MCSearchResult {
        var all: [MCListing] = []
        var numFound = 0
        var calls = 0
        var start = 0
        for _ in 0..<maxPages {
            let (page, found) = try await fetchPage(item: item, location: location, privateParty: privateParty, start: start)
            calls += 1
            numFound = found
            all.append(contentsOf: page)
            start += 50
            if all.count >= found || page.isEmpty { break }
        }
        return MCSearchResult(listings: all, numFound: numFound, apiCallsUsed: calls)
    }

    private func fetchPage(item: WatchItem, location: SearchLocation, privateParty: Bool, start: Int) async throws -> ([MCListing], Int) {
        var comps = URLComponents(string: privateParty ? Self.fsboBase : Self.dealerBase)!
        var q: [URLQueryItem] = [
            URLQueryItem(name: "api_key", value: apiKey),
            URLQueryItem(name: "zip", value: location.zip),
            URLQueryItem(name: "radius", value: String(location.radiusMiles)),
            URLQueryItem(name: "rows", value: "50"),
            URLQueryItem(name: "start", value: String(start)),
            URLQueryItem(name: "sort_by", value: "price"),
            URLQueryItem(name: "sort_order", value: "asc"),
        ]
        if !privateParty {
            q.append(URLQueryItem(name: "car_type", value: "used"))
        }
        if let a = item.yearMin, let b = item.yearMax {
            q.append(URLQueryItem(name: "year", value: a == b ? String(a) : (a...b).map(String.init).joined(separator: ",")))
        } else if let a = item.yearMin {
            q.append(URLQueryItem(name: "year", value: String(a)))
        }
        if !item.make.isEmpty { q.append(URLQueryItem(name: "make", value: item.make)) }
        if !item.model.isEmpty { q.append(URLQueryItem(name: "model", value: item.model)) }
        if let c = item.cylinders { q.append(URLQueryItem(name: "cylinders", value: String(c))) }
        if let m = item.maxMiles { q.append(URLQueryItem(name: "miles_range", value: "0-\(m)")) }
        if let p = item.maxPrice { q.append(URLQueryItem(name: "price_range", value: "1-\(p)")) }
        if item.requireOneOwner { q.append(URLQueryItem(name: "carfax_1_owner", value: "true")) }
        if item.requireCleanTitle { q.append(URLQueryItem(name: "carfax_clean_title", value: "true")) }
        comps.queryItems = q

        guard let url = comps.url else { throw MarketCheckError(message: "Bad URL") }
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse else {
            throw MarketCheckError(message: "No HTTP response")
        }
        guard http.statusCode == 200 else {
            let body = String(data: data.prefix(300), encoding: .utf8) ?? ""
            throw MarketCheckError(message: "HTTP \(http.statusCode): \(body)", statusCode: http.statusCode)
        }
        let decoded = try JSONDecoder().decode(MCSearchResponse.self, from: data)
        let listings = decoded.listings ?? []
        // Post-filter: trim substring (MarketCheck trim param is exact-match, so filter locally)
        let filtered: [MCListing]
        if item.trimContains.isEmpty {
            filtered = listings
        } else {
            let needle = item.trimContains.lowercased()
            filtered = listings.filter {
                ($0.build?.trim ?? "").lowercased().contains(needle)
                || ($0.heading ?? "").lowercased().contains(needle)
            }
        }
        return (filtered, decoded.numFound ?? listings.count)
    }
}
