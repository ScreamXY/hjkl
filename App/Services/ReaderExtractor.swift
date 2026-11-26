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

    func extract(_ url: URL, timeout: Duration = .seconds(12)) async -> ReaderDocument? {
        var configuration = WebPage.Configuration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.userContentController.addUserScript(
            WKUserScript(source: Self.script, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient)
        )
        let page = WebPage(configuration: configuration)
        await Self.load(url, in: page, timeout: timeout)
        guard !Task.isCancelled else {
            return nil
        }
        let result = try? await page.callJavaScript(
            "return typeof hjklExtract === 'function' ? hjklExtract() : null;",
            contentWorld: .defaultClient
        )
        guard let json = result as? String,
              let document = try? ReaderDocument.decode(json: json),
              document.wordCount >= Self.minimumWords
        else {
            return nil
        }
        return document
    }

    /// Waits until the page has finished loading, or until the timeout. Slow ads and trackers
    /// often keep a page "loading" long after the article is in the DOM.
    private static func load(_ url: URL, in page: WebPage, timeout: Duration) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let finish = ResumeOnce(continuation)
            Task { @MainActor in
                do {
                    for try await event in page.load(URLRequest(url: url)) {
                        if event == .finished {
                            break
                        }
                    }
                } catch {
                    // A failed load still may have a usable DOM; the caller tries anyway.
                }
                finish.resume()
            }
            Task { @MainActor in
                try? await Task.sleep(for: timeout)
                finish.resume()
            }
        }
        page.stopLoading()
    }
}

/// Resumes a continuation once, whichever of the racing tasks comes first.
@MainActor
private final class ResumeOnce {
    private var continuation: CheckedContinuation<Void, Never>?

    init(_ continuation: CheckedContinuation<Void, Never>) {
        self.continuation = continuation
    }

    func resume() {
        continuation?.resume()
        continuation = nil
    }
}
