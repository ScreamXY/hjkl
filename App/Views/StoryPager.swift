import SwiftUI

/// The horizontal pages of one story, like an Instagram carousel:
/// cover → TL;DR → article pages → top comments.
struct StoryPager: View {
    enum Item: Hashable {
        case cover
        case summary
        case readerStatus
        case reader(Int)
        case discussion
    }

    let model: FeedModel
    let content: StoryContent
    let insets: EdgeInsets
    let actions: StoryActions
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The page the scroll view shows. Swipes write it; keys and launch arguments move the
    /// scroll view through `ScrollViewReader`, which also works for a start page other than 0.
    @State private var visiblePage: Int?

    private var story: Story { content.story }
    private var wantedPage: Int { model.pageIndex[story.id] ?? 0 }

    var body: some View {
        GeometryReader { proxy in
            let readerPages = pages(for: proxy.size)
            let items = items(readerPageCount: readerPages.count)
            ZStack(alignment: .bottom) {
                ScrollViewReader { scroller in
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 0) {
                            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                                page(item, readerPages: readerPages)
                                    .containerRelativeFrame([.horizontal, .vertical])
                                    .id(index)
                            }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.paging)
                    .scrollPosition(id: $visiblePage)
                    .scrollIndicators(.hidden)
                    .onChange(of: visiblePage) { _, page in
                        if let page, page != wantedPage {
                            model.pageIndex[story.id] = page
                        }
                    }
                    .onChange(of: wantedPage) { _, page in
                        scroll(scroller, to: page, count: items.count)
                    }
                    .onChange(of: items.count) { _, count in
                        scroll(scroller, to: wantedPage, count: count)
                    }
                    .task {
                        scroll(scroller, to: wantedPage, count: items.count)
                    }
                }

                StoryActionBar(
                    story: story,
                    pageCount: items.count,
                    pageIndex: model.pageIndex[story.id] ?? 0,
                    actions: actions
                )
                .padding(.horizontal, 16)
                .padding(.bottom, insets.bottom + 8)
            }
            .onAppear { model.pageCount[story.id] = items.count }
            .onChange(of: items.count) { _, count in
                model.pageCount[story.id] = count
            }
        }
        .background(Color.black)
    }

    private func items(readerPageCount: Int) -> [Item] {
        if story.kind == .comment {
            return [.cover]
        }
        var items: [Item] = [.cover]
        if content.canSummarize {
            items.append(.summary)
        }
        switch content.reader {
        case .loaded where readerPageCount > 0:
            items += (0..<readerPageCount).map(Item.reader)
        case .idle, .loading:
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
    private func page(_ item: Item, readerPages: [ReaderPage]) -> some View {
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
        guard let document = content.document else {
            return nil
        }
        let minutes = max(1, document.wordCount / 230)
        let parts = [document.siteName ?? story.domain, document.byline, "\(minutes) min read"].compactMap { $0 }
        return parts.joined(separator: " · ")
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

    private func scroll(_ scroller: ScrollViewProxy, to page: Int, count: Int) {
        let target = min(page, max(count - 1, 0))
        guard target != (visiblePage ?? 0) else {
            return
        }
        scroller.scrollTo(target, anchor: .leading)
        visiblePage = target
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
    let story: Story
    let pageCount: Int
    let pageIndex: Int
    let actions: StoryActions

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                if story.kind == .comment || (story.commentCount ?? 0) > 0 {
                    Button {
                        actions.openComments(story)
                    } label: {
                        Label(story.kind == .comment ? "Thread" : "\(story.commentCount ?? 0)", systemImage: "bubble.left.and.bubble.right")
                            .monospacedDigit()
                    }
                    .buttonStyle(.glass)
                    .accessibilityLabel("Comments")
                }

                Spacer(minLength: 0)
                PageDots(count: pageCount, index: pageIndex)
                Spacer(minLength: 0)

                ShareLink(item: story.kind == .comment ? URL(string: "https://news.ycombinator.com/item?id=\(story.id)")! : story.shareURL) {
                    Image(systemName: "square.and.arrow.up")
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Share")

                Button {
                    actions.openWeb(story.url ?? story.discussionURL)
                } label: {
                    Image(systemName: "safari")
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Open website")
            }
            .frame(maxWidth: 720)
        }
        .environment(\.colorScheme, .dark)
    }
}

struct PageDots: View {
    let count: Int
    let index: Int

    var body: some View {
        Group {
            if count <= 1 {
                EmptyView()
            } else if count <= 8 {
                HStack(spacing: 6) {
                    ForEach(0..<count, id: \.self) { dot in
                        Circle()
                            .fill(dot == index ? Color.white : Color.white.opacity(0.35))
                            .frame(width: 7, height: 7)
                    }
                }
            } else {
                Text("\(index + 1) / \(count)")
                    .font(.footnote.weight(.semibold))
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, count > 1 ? 12 : 0)
        .padding(.vertical, 8)
        .glassEffect(count > 1 ? .regular : .identity, in: .capsule)
        .animation(.snappy, value: index)
        .accessibilityLabel("Page \(index + 1) of \(count)")
    }
}
