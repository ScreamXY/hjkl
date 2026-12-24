import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

/// The horizontal pages of one story, like an Instagram carousel:
/// cover → TL;DR → article pages → top comments.
struct StoryPager: View {
    let model: FeedModel
    let content: StoryContent
    let insets: EdgeInsets
    let actions: StoryActions
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var story: Story { content.story }

    var body: some View {
        GeometryReader { proxy in
            let readerPages = pages(for: proxy.size)
            let items = items(readerPageCount: readerPages.count)
            ZStack(alignment: .bottom) {
                Pager(axis: .horizontal, ids: Array(items.indices), position: pageBinding) { index in
                    page(items[index], readerPages: readerPages)
                }

                StoryActionBar(
                    model: model,
                    content: content,
                    pageCount: items.count,
                    pageIndex: model.pageIndex[story.id] ?? 0,
                    actions: actions
                )
                .padding(.horizontal, 16)
                .padding(.bottom, insets.bottom + 8)
            }
            .onAppear { model.setPages(items, of: story.id) }
            .onChange(of: items) { _, items in
                model.setPages(items, of: story.id)
            }
        }
        .background(Color.black)
    }

    private var pageBinding: Binding<Int?> {
        let id = story.id
        return Binding(
            get: { model.pageIndex[id] ?? 0 },
            set: { model.showPage($0 ?? 0, of: id) }
        )
    }

    private func items(readerPageCount: Int) -> [StoryPage] {
        if story.kind == .comment {
            return [.cover]
        }
        var items: [StoryPage] = [.cover]
        if content.canSummarize {
            items.append(.summary)
        }
        switch content.reader {
        case .loaded where readerPageCount > 0:
            items += (0..<readerPageCount).map(StoryPage.reader)
        case .idle, .loading, .failed:
            items.append(.readerStatus)
        case .unavailable where story.url != nil:
            items.append(.readerStatus)
        default:
            break
        }
        if (story.commentCount ?? 0) > 0 {
            items.append(.discussion)
        }
        return items
    }

    @ViewBuilder
    private func page(_ item: StoryPage, readerPages: [ReaderPage]) -> some View {
        switch item {
        case .cover:
            if story.kind == .comment {
                CommentCardPage(story: story, insets: insets, actions: actions)
            } else {
                CoverPage(content: content, insets: insets)
            }
        case .summary:
            SummaryPage(content: content, insets: insets)
        case .readerStatus:
            ReaderStatusPage(content: content, insets: insets, actions: actions)
        case .reader(let index):
            switch readerPages[index] {
            case .text(let blocks):
                ReaderTextPage(
                    blocks: blocks,
                    header: index == 0 ? readerHeader : nil,
                    footer: "\(index + 1) / \(readerPages.count)",
                    insets: insets
                )
            case .image(let block):
                ReaderImagePage(block: block, insets: insets)
            }
        case .discussion:
            DiscussionPage(content: content, insets: insets, actions: actions)
        }
    }

    private var readerHeader: String? {
        content.document?.headerLine(fallbackSiteName: story.domain)
    }

    private func pages(for size: CGSize) -> [ReaderPage] {
        let layout = ReaderLayout(size: size, insets: insets)
        let key = StoryContent.PaginationKey(width: size.width, height: size.height, textScale: Double(dynamicTypeSize.hashValue))
        return content.readerPages(key: key) { document in
            ReaderPaginator(
                pageHeight: layout.textHeight,
                blockSpacing: ReaderStyle.blockSpacing
            ) { block in
                ReaderStyle.measure(block, width: layout.columnWidth)
            }
            .pages(for: document.bodyBlocks)
        }
    }
}

/// Where text goes on a page: below the header, above the action bar, in a readable column.
struct ReaderLayout {
    static let headerHeight: CGFloat = 84
    static let actionBarHeight: CGFloat = 72
    static let footerHeight: CGFloat = 26

    let size: CGSize
    let insets: EdgeInsets

    var columnWidth: CGFloat { min(size.width - 48, ReaderStyle.maxColumnWidth) }
    var topPadding: CGFloat { insets.top + Self.headerHeight }
    var bottomPadding: CGFloat { insets.bottom + Self.actionBarHeight }
    /// Text height per page, with a small safety margin for rounding between measuring and drawing.
    var textHeight: Double { Double(size.height - topPadding - bottomPadding - Self.footerHeight) * 0.96 }
}

/// Comments, page dots, share and "open website" — always in the same place.
struct StoryActionBar: View {
    let model: FeedModel
    let content: StoryContent
    let pageCount: Int
    let pageIndex: Int
    let actions: StoryActions
    @State private var savedFeedback = 0

    private var story: Story { content.story }
    private var isSaved: Bool { model.isSaved(story) }

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                if story.kind == .comment || (story.commentCount ?? 0) > 0 {
                    Button {
                        actions.openComments(story)
                    } label: {
                        Label(story.kind == .comment ? "Thread" : "\(story.commentCount ?? 0)", systemImage: "bubble.left.and.bubble.right")
                            .monospacedDigit()
                            .lineLimit(1)
                            .fixedSize()
                    }
                    .buttonStyle(.glass)
                    .accessibilityShowsLargeContentViewer()
                    .accessibilityLabel(story.kind == .comment ? "Thread" : (story.commentCount ?? 0).counted("comment", "comments"))
                }

                Button {
                    if model.toggleSaved(story) {
                        savedFeedback += 1
                    }
                } label: {
                    Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                        .contentTransition(.symbolEffect(.replace))
                }
                .barIconButton()
                .accessibilityLabel(isSaved ? "Remove from Saved" : "Save")
                .sensoryFeedback(.success, trigger: savedFeedback)

                PageDots(count: pageCount, index: pageIndex)

                ShareMenu(story: story, summary: content.shareableSummary)

                Button {
                    actions.openWeb(story.url ?? story.discussionURL)
                } label: {
                    Image(systemName: "safari")
                }
                .barIconButton()
                .accessibilityLabel("Open website")
            }
            .frame(maxWidth: 720)
        }
        .barTypeSize()
        .environment(\.colorScheme, .dark)
    }
}

/// Share the article, the HN discussion, the TL;DR, or copy the link.
struct ShareMenu: View {
    let story: Story
    var summary: String?

    var body: some View {
        Menu {
            if story.kind == .comment {
                ShareLink(item: commentURL, subject: Text(story.storyTitle ?? "Comment"), preview: SharePreview("Comment by \(story.author ?? "someone")")) {
                    Label("Share comment", systemImage: "text.bubble")
                }
            } else if let url = story.url {
                ShareLink(item: url, subject: Text(story.title), preview: SharePreview(story.title)) {
                    Label("Share article", systemImage: "link")
                }
            }
            ShareLink(item: story.discussionURL, subject: Text(story.discussionStory.title), preview: SharePreview("\(story.discussionStory.title) — discussion")) {
                Label("Share HN discussion", systemImage: "bubble.left.and.bubble.right")
            }
            if let summary {
                ShareLink(item: summary, subject: Text(story.title), preview: SharePreview("TL;DR: \(story.title)")) {
                    Label("Share TL;DR", systemImage: "sparkles")
                }
            }
            Divider()
            Button("Copy link", systemImage: "doc.on.doc") {
                Clipboard.copy(story.kind == .comment ? commentURL : story.shareURL)
            }
        } label: {
            Image(systemName: "square.and.arrow.up")
        }
        .menuStyle(.button)
        .barIconButton()
        .accessibilityLabel("Share")
    }

    private var commentURL: URL {
        URL(string: "https://news.ycombinator.com/item?id=\(story.id)")!
    }
}

enum Clipboard {
    @MainActor
    static func copy(_ url: URL) {
        #if canImport(UIKit)
        UIPasteboard.general.url = url
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
        #endif
    }
}

/// The page indicator in the middle of an action bar. It takes the free space of the bar, also
/// when a single page needs no dots.
struct PageDots: View {
    let count: Int
    let index: Int
    /// For the UI tests: stories and comment replies each have their own.
    var identifier = "page-indicator"

    var body: some View {
        ZStack {
            if count > 1 {
                indicator
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .glassEffect(.regular, in: .capsule)
                    .animation(.snappy, value: index)
                    .accessibilityLabel("Page \(index + 1) of \(count)")
                    .accessibilityIdentifier(identifier)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var indicator: some View {
        if count <= 8 {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    ForEach(0..<count, id: \.self) { dot in
                        Circle()
                            .fill(dot == index ? Color.white : Color.white.opacity(0.35))
                            .frame(width: 7, height: 7)
                    }
                }
                number
            }
        } else {
            number
        }
    }

    private var number: some View {
        Text("\(index + 1) / \(count)")
            .font(.footnote.weight(.semibold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}
