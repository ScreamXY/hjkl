import Foundation
import Observation

/// Everything hjkl loads for one story: preview image, readable article, comments and the
/// on-device summaries. Created per story and cached by its feed.
@MainActor
@Observable
final class StoryContent {
    enum ReaderState: Equatable {
        case idle
        case loading
        case loaded(ReaderDocument)
        /// The page has no readable article.
        case unavailable
        /// The page did not load. `loadReader()` tries again.
        case failed
    }

    enum SummaryState: Equatable {
        case idle
        case working
        case done([String])
        case failed
    }

    /// Replaced by `update(_:)` when a refresh brings new points and comment counts.
    private(set) var story: Story
    private(set) var previewURL: URL?
    private(set) var reader: ReaderState = .idle
    private(set) var comments: [Comment]?
    private(set) var commentsFailed = false
    private(set) var articleSummary: SummaryState = .idle
    private(set) var discussionSummary: SummaryState = .idle
    /// The last `activate()` is done with the summaries. Before that, an idle summary still waits
    /// for its turn: they are made one after the other.
    private(set) var hasSummarized = false

    @ObservationIgnored private var previewRequested = false
    /// The loads in flight. A second caller waits for the same load instead of returning early.
    @ObservationIgnored private var readerTask: Task<Void, Never>?
    @ObservationIgnored private var commentsTask: Task<Void, Never>?
    @ObservationIgnored private var pagination: (key: PaginationKey, pages: [ReaderPage])?

    private var services: Services { .shared }

    init(story: Story) {
        self.story = story
        if story.url == nil || story.kind == .comment {
            let blocks = story.kind == .comment ? [] : HNHTML.blocks(from: story.textHTML ?? "")
            reader = blocks.isEmpty ? .unavailable : .loaded(ReaderDocument(title: story.title, siteName: "Hacker News", blocks: blocks))
        } else if story.linksToDocument {
            reader = .unavailable
        }
    }

    /// Takes the fresh copy of the story after a refresh. What is already loaded stays.
    func update(_ fresh: Story) {
        guard fresh.id == story.id, fresh != story else {
            return
        }
        story = fresh
    }

    /// The article is still on its way (not loaded, and not given up).
    var isReaderPending: Bool {
        reader == .idle || reader == .loading
    }

    var document: ReaderDocument? {
        if case .loaded(let document) = reader {
            return document
        }
        return nil
    }

    /// The TL;DR as text to share: title, bullets and link.
    var shareableSummary: String? {
        guard case .done(let bullets) = articleSummary else {
            return nil
        }
        var lines = [story.title, ""] + bullets.map { "• \($0)" }
        if case .done(let discussion) = discussionSummary {
            lines += ["", "What HN says:"] + discussion.map { "• \($0)" }
        }
        lines += ["", story.shareURL.absoluteString]
        return lines.joined(separator: "\n")
    }

    var canSummarize: Bool {
        story.kind != .comment && Preferences.summariesEnabled && services.summarizer.isAvailable && (story.url != nil || story.textHTML != nil || (story.commentCount ?? 0) > 0)
    }

    // MARK: Loading

    /// Cheap work for stories near the current one: the cover image.
    func prefetchPreview() async {
        guard !previewRequested, let url = story.url, story.kind != .comment else {
            return
        }
        previewRequested = true
        do {
            let image = try await services.previewImage(for: url)
            if previewURL == nil {
                previewURL = image
            }
        } catch {
            previewRequested = false // the page was not reachable: the next call tries again
        }
    }

    /// Loads the article, or waits for the load already in flight (the feed prefetches the next
    /// story). Tries again after a failed load.
    func loadReader() async {
        if let readerTask {
            await readerTask.value
            return
        }
        guard reader == .idle || reader == .failed, let url = story.url else {
            return
        }
        reader = .loading
        let task = Task {
            do {
                if let document = try await services.document(for: url) {
                    reader = .loaded(document)
                    if previewURL == nil {
                        previewURL = document.leadImageURL
                    }
                } else {
                    reader = .unavailable
                }
            } catch {
                reader = .failed
            }
            readerTask = nil
        }
        readerTask = task
        await task.value
    }

    /// Loads the comments, or waits for the load already in flight. Tries again after a failed
    /// load.
    func loadComments() async {
        if let commentsTask {
            await commentsTask.value
            return
        }
        guard comments == nil, (story.commentCount ?? 0) > 0 || story.kind == .comment else {
            return
        }
        commentsFailed = false
        let task = Task {
            comments = try? await services.comments(for: story)
            commentsFailed = comments == nil
            commentsTask = nil
        }
        commentsTask = task
        await task.value
    }

    /// Full work for the story on screen: article, comments, then the summaries.
    func activate() async {
        hasSummarized = false // a retry can bring an article that was not there the first time
        async let preview: Void = prefetchPreview()
        async let article: Void = loadReader()
        async let thread: Void = loadComments()
        _ = await (preview, article, thread)
        await summarize()
        // Also when summaries are off: turned on later, the page must not wait for a run that ended.
        hasSummarized = true
    }

    private func summarize() async {
        guard canSummarize else {
            return
        }
        if articleSummary == .idle, let document {
            articleSummary = .working
            let title = story.title
            let text = document.plainText
            let bullets = await services.summarizer.bullets { SummaryPrompt.article(title: title, text: text, limit: $0) }
            articleSummary = bullets.map(SummaryState.done) ?? .failed
        }
        if discussionSummary == .idle, let comments, !comments.isEmpty {
            discussionSummary = .working
            let title = story.title
            let bullets = await services.summarizer.bullets { SummaryPrompt.discussion(title: title, comments: comments, limit: $0) }
            discussionSummary = bullets.map(SummaryState.done) ?? .failed
        }
    }

    // MARK: Pages

    struct PaginationKey: Equatable {
        var width: Double
        var height: Double
        var textScale: Double
    }

    /// The article as screen-sized pages, cached for one page size.
    func readerPages(key: PaginationKey, paginate: (ReaderDocument) -> [ReaderPage]) -> [ReaderPage] {
        guard let document else {
            return []
        }
        if let pagination, pagination.key == key {
            return pagination.pages
        }
        let pages = paginate(document)
        pagination = (key, pages)
        return pages
    }
}
