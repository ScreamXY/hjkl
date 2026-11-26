import Foundation

/// URLs of the two public Hacker News APIs.
public enum HNEndpoint {
    static let firebase = URL(string: "https://hacker-news.firebaseio.com/v0/")!
    static let algolia = URL(string: "https://hn.algolia.com/api/v1/")!

    public static func list(_ name: String) -> URL {
        firebase.appending(path: "\(name).json")
    }

    public static func item(_ id: Int) -> URL {
        firebase.appending(path: "item/\(id).json")
    }

    /// The story with its whole comment tree in one request.
    public static func itemTree(_ id: Int) -> URL {
        algolia.appending(path: "items/\(id)")
    }

    /// Stories posted on one day, best first. Algolia's `front_page` tag only covers today,
    /// so this approximates HN's /front?day= page by points.
    public static func stories(from start: Date, to end: Date, page: Int, hitsPerPage: Int) -> URL {
        algoliaURL("search", [
            ("tags", "story"),
            ("numericFilters", "created_at_i>=\(Int(start.timeIntervalSince1970)),created_at_i<\(Int(end.timeIntervalSince1970))"),
            ("page", "\(page)"),
            ("hitsPerPage", "\(hitsPerPage)"),
        ])
    }

    /// The newest comments on the whole site (HN's /newcomments), optionally older than a time.
    public static func latestComments(before: Int?, hitsPerPage: Int) -> URL {
        var query = [("tags", "comment"), ("hitsPerPage", "\(hitsPerPage)")]
        if let before {
            query.append(("numericFilters", "created_at_i<\(before)"))
        }
        return algoliaURL("search_by_date", query)
    }

    private static func algoliaURL(_ path: String, _ query: [(String, String)]) -> URL {
        var components = URLComponents(url: algolia.appending(path: path), resolvingAgainstBaseURL: false)!
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        components.percentEncodedQuery = query
            .map { "\($0.0)=\($0.1.addingPercentEncoding(withAllowedCharacters: allowed) ?? $0.1)" }
            .joined(separator: "&")
        return components.url!
    }
}

public enum HNClientError: Error, Equatable {
    case badStatus(Int)
}

/// Reads Hacker News through the official Firebase API and the Algolia search API.
/// No login, no scraping of news.ycombinator.com.
public struct HNClient: Sendable {
    public var session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func ids(for feed: Feed) async throws -> [Int] {
        guard let list = feed.firebaseList else {
            return []
        }
        return try await get([Int].self, from: HNEndpoint.list(list))
    }

    public func item(_ id: Int) async throws -> FirebaseItem? {
        try await get(FirebaseItem?.self, from: HNEndpoint.item(id))
    }

    /// Loads items in parallel and keeps the order of `ids`. Missing, deleted and dead
    /// items, and items that fail to load, are left out.
    public func stories(_ ids: [Int]) async -> [Story] {
        await withTaskGroup(of: (Int, Story?).self) { group in
            for (index, id) in ids.enumerated() {
                group.addTask {
                    (index, try? await item(id)?.story)
                }
            }
            var results: [(Int, Story)] = []
            for await (index, story) in group {
                if let story {
                    results.append((index, story))
                }
            }
            return results.sorted { $0.0 < $1.0 }.map(\.1)
        }
    }

    public func stories(on day: Date, calendar: Calendar = .current, page: Int, perPage: Int) async throws -> (stories: [Story], hasMore: Bool) {
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
        let response = try await get(AlgoliaSearchResponse.self, from: HNEndpoint.stories(from: start, to: end, page: page, hitsPerPage: perPage))
        let hasMore = (response.nbPages ?? 0) > page + 1
        return (response.hits.compactMap(\.story), hasMore)
    }

    public func latestComments(before: Int?, count: Int) async throws -> [Story] {
        try await get(AlgoliaSearchResponse.self, from: HNEndpoint.latestComments(before: before, hitsPerPage: count))
            .hits.compactMap(\.story)
    }

    public func itemTree(_ id: Int) async throws -> AlgoliaItem {
        try await get(AlgoliaItem.self, from: HNEndpoint.itemTree(id))
    }

    /// The Open Graph image of a web page. Reads at most the first 512 KB, and stops at `</head>`.
    public func previewImage(for page: URL) async -> URL? {
        var request = URLRequest(url: page, timeoutInterval: 8)
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")
        guard let (bytes, response) = try? await session.bytes(for: request) else {
            return nil
        }
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              http.value(forHTTPHeaderField: "Content-Type")?.lowercased().contains("html") ?? true
        else {
            return nil
        }
        var data = Data()
        var lastCheck = 0
        do {
            for try await byte in bytes {
                data.append(byte)
                if data.count - lastCheck >= 8_192 {
                    lastCheck = data.count
                    if data.count >= 524_288 || String(decoding: data.suffix(8_200), as: UTF8.self).range(of: "</head", options: .caseInsensitive) != nil {
                        break
                    }
                }
            }
        } catch {
            guard !data.isEmpty else {
                return nil
            }
        }
        return MetaImage.imageURL(inHTML: String(decoding: data, as: UTF8.self), baseURL: response.url ?? page)
    }

    func get<T: Decodable>(_ type: T.Type, from url: URL) async throws -> T {
        let (data, response) = try await session.data(from: url)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw HNClientError.badStatus(http.statusCode)
        }
        return try JSONDecoder().decode(T.self, from: data)
    }
}
