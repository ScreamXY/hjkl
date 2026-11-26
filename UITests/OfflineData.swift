import Foundation

/// The data the app gets in offline mode (`App/Debug/Fixtures.swift`): every URL the app asks for
/// during the UI tests, mapped to a file in `Fixtures/`. Any other URL fails in the app as if the
/// device were offline, so a new request in the app shows up as a failing test, not as a test that
/// quietly uses the network.
enum OfflineData {
    /// Three stories in the Top feed. 1001 and 1002 link to articles and have comments; 1003 is an
    /// Ask HN text post. The first thread of 1001 has 4 comments: 1101 → 1103 → 1105, and 1104.
    static let files: [String: String] = [
        "https://hacker-news.firebaseio.com/v0/topstories.json": "topstories.json",
        "https://hacker-news.firebaseio.com/v0/item/1001.json": "item-1001.json",
        "https://hacker-news.firebaseio.com/v0/item/1002.json": "item-1002.json",
        "https://hacker-news.firebaseio.com/v0/item/1003.json": "item-1003.json",
        "https://hn.algolia.com/api/v1/items/1001": "algolia-item-1001.json",
        "https://hn.algolia.com/api/v1/items/1002": "algolia-item-1002.json",
        "https://example.com/hjkl/keys": "keys.html",
        "https://example.com/hjkl/pages": "pages.html",
    ]

    /// The value of the app's `HJKL_FIXTURES` environment variable: URL → response body as JSON.
    static func environmentValue() throws -> String {
        let bundle = Bundle(for: BundleToken.self)
        var responses: [String: String] = [:]
        for (url, file) in files {
            let name = (file as NSString).deletingPathExtension
            let type = (file as NSString).pathExtension
            guard let fileURL = bundle.url(forResource: name, withExtension: type) else {
                throw MissingFixture(file: file)
            }
            responses[url] = try String(contentsOf: fileURL, encoding: .utf8)
        }
        return String(decoding: try JSONEncoder().encode(responses), as: UTF8.self)
    }

    struct MissingFixture: Error {
        let file: String
    }

    private final class BundleToken {}
}
