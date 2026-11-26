#if DEBUG
import Foundation

/// Offline mode for the UI tests (`UITests/`). The test passes every response the app may ask
/// for in the `HJKL_FIXTURES` environment variable: a JSON object from URL to response body.
/// The app then answers all `URLSession` requests from it, and reader mode loads the article
/// HTML from it. Any other URL fails as if the device were offline, so a UI test never reaches
/// the network and always sees the same stories. Release builds do not contain this code.
enum Fixtures {
    static let environmentKey = "HJKL_FIXTURES"

    /// URL → response body, or nil when the app is not in offline mode.
    static let responses: [String: String]? = {
        guard let json = ProcessInfo.processInfo.environment[environmentKey] else {
            return nil
        }
        guard let responses = try? JSONDecoder().decode([String: String].self, from: Data(json.utf8)) else {
            assertionFailure("\(environmentKey) is not a JSON object of strings")
            return nil
        }
        return responses
    }()

    static var isActive: Bool { responses != nil }

    static func body(for url: URL) -> String? {
        responses?[url.absoluteString]
    }

    /// Call once at launch, before the first request.
    static func installIfRequested() {
        guard isActive else {
            return
        }
        // Earlier runs with live data may have filled the HTTP cache.
        URLCache.shared = URLCache(memoryCapacity: 0, diskCapacity: 0)
        URLProtocol.registerClass(FixtureURLProtocol.self)
    }
}

/// Answers every HTTP(S) request of the shared `URLSession` from `Fixtures`.
final class FixtureURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool {
        ["http", "https"].contains(request.url?.scheme)
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url, let body = Fixtures.body(for: url),
              let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": body.hasPrefix("<") ? "text/html; charset=utf-8" : "application/json"]
              )
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
#endif
