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
        case unavailable
    }

    enum SummaryState: Equatable {
        case idle
        case working
        case done([String])
        case failed
    }

    let story: Story
    private(set) var previewURL: URL?
    private(set) var reader: ReaderState = .idle
    private(set) var comments: [Comment]?
    private(set) var commentsFailed = false
    private(set) var articleSummary: SummaryState = .idle
    private(set) var discussionSummary: SummaryState = .idle

    @ObservationIgnored private var previewRequested = false
    @ObservationIgnored private var commentsRequested = false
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
        let image = await services.previewImage(for: url)
        if previewURL == nil {
            previewURL = image
        }
    }

    func loadReader() async {
        guard reader == .idle, let url = story.url else {
            return
        }
        reader = .loading
        if let document = await services.document(for: url) {
            reader = .loaded(document)
            if previewURL == nil {
                previewURL = document.leadImageURL
            }
        } else {
            reader = .unavailable
        }
    }

    func loadComments() async {
        guard !commentsRequested, (story.commentCount ?? 0) > 0 || story.kind == .comment else {
            return
        }
        commentsRequested = true
        commentsFailed = false
        comments = await services.comments(for: story)
        if comments == nil {
            commentsFailed = true
            commentsRequested = false
        }
    }

    /// Full work for the story on screen: article, comments, then the summaries.
    func activate() async {
        async let preview: Void = prefetchPreview()
        async let article: Void = loadReader()
        async let thread: Void = loadComments()
        _ = await (preview, article, thread)
        await summarize()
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
