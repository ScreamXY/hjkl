import Foundation
import WebKit

/// hjkl's reader mode. WebKit has no public Reader API (Reader is a Safari feature), so this
/// does what Firefox for iOS does: load the page in a hidden `WebPage`, run Mozilla's
/// Readability.js in an isolated content world, and return the article as blocks.
@MainActor
final class ReaderExtractor {
    private static let script: String = {
        let parts = ["Readability", "Extractor"].compactMap { name -> String? in
            guard let url = Bundle.main.url(forResource: name, withExtension: "js") else {
                assertionFailure("Missing \(name).js in the app bundle")
                return nil
            }
            return try? String(contentsOf: url, encoding: .utf8)
        }
        return parts.joined(separator: "\n;\n")
    }()

    /// Articles shorter than this are probably not articles (landing pages, paywalls, apps).
    static let minimumWords = 80

    /// The page did not load (no connection, timeout), so nothing is known about its article.
    struct PageDidNotLoad: Error {}

    /// The article of a page, or nil when the page loaded and has none. Throws `PageDidNotLoad`
    /// when the page did not load and gave no article, so the caller can try again later.
    func extract(_ url: URL, timeout: Duration = .seconds(12)) async throws -> ReaderDocument? {
        #if DEBUG
        // Offline mode (UI tests): WebKit does not use URLSession, so a page without a fixture
        // would reach the network.
        if Fixtures.isActive, Fixtures.body(for: url) == nil {
            return nil
        }
        if let delay = DebugLaunch.readerDelay {
            try? await Task.sleep(for: .seconds(delay))
        }
        #endif
        var configuration = WebPage.Configuration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient)
        )
        let page = WebPage(configuration: configuration)
        let didLoad = await Self.load(url, in: page, timeout: timeout)
        try Task.checkCancellation()
        // A page that failed or is still loading may have a usable DOM: try anyway.
        let result = try? await page.callJavaScript(
            "return typeof hjklExtract === 'function' ? hjklExtract() : null;",
            contentWorld: .defaultClient
        )
        if let json = result as? String,
           let document = try? ReaderDocument.decode(json: json),
           document.wordCount >= Self.minimumWords {
            return document
        }
        guard didLoad else {
            throw PageDidNotLoad()
        }
        return nil
    }

    /// Waits until the page has finished loading, or until the timeout. Slow ads and trackers
    /// often keep a page "loading" long after the article is in the DOM. Returns false when
    /// the load failed or ran into the timeout.
    private static func load(_ url: URL, in page: WebPage, timeout: Duration) async -> Bool {
        let didLoad = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let finish = ResumeOnce(continuation)
            Task { @MainActor in
                do {
                    #if DEBUG
                    if let html = Fixtures.body(for: url) {
                        try await untilFinished(page.load(html: html, baseURL: url))
                        finish.resume(returning: true)
                        return
                    }
                    #endif
                    try await untilFinished(page.load(URLRequest(url: url)))
                    finish.resume(returning: true)
                } catch {
                    finish.resume(returning: false)
                }
            }
            Task { @MainActor in
                try? await Task.sleep(for: timeout)
                finish.resume(returning: false)
            }
        }
        page.stopLoading()
        return didLoad
    }

    private static func untilFinished(_ events: some AsyncSequence<WebPage.NavigationEvent, any Error>) async throws {
        for try await event in events where event == .finished {
            break
        }
    }
}

/// Resumes a continuation once, whichever of the racing tasks comes first.
@MainActor
private final class ResumeOnce {
    private var continuation: CheckedContinuation<Bool, Never>?

    init(_ continuation: CheckedContinuation<Bool, Never>) {
        self.continuation = continuation
    }

    func resume(returning value: Bool) {
        continuation?.resume(returning: value)
        continuation = nil
    }
}
