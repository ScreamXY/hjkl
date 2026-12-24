import SwiftUI

/// The comments of one story, loaded once and shown as pages or as a list.
@MainActor
@Observable
final class CommentsModel {
    let story: Story
    private(set) var comments: [Comment]?
    private(set) var failed = false
    private(set) var threads: [CommentThread] = []
    /// The thread on screen (its top-level comment id).
    var currentThreadID: Int?
    /// The horizontal page of each thread.
    var pageIndex: [Int: Int] = [:]
    private(set) var pageCount: [Int: Int] = [:]
    /// Counts presses of "n" in the list layout; the list jumps to the next thread on each.
    var nextThreadRequests = 0

    @ObservationIgnored private var threadIndex: [Int: Int] = [:]
    @ObservationIgnored private var pagination: [Int: (key: StoryContent.PaginationKey, pages: [CommentPage])] = [:]

    init(story: Story) {
        self.story = story
    }

    func load() async {
        guard comments == nil else {
            return
        }
        failed = false
        let loaded = try? await Services.shared.comments(for: story)
        failed = loaded == nil
        // Off the main thread: a story can have more than a thousand comments to parse.
        threads = await Task.detached { CommentTree.threads(for: loaded ?? []) }.value
        threadIndex = Dictionary(threads.enumerated().map { ($1.id, $0) }, uniquingKeysWith: { first, _ in first })
        currentThreadID = threads.first?.id
        comments = loaded
        #if DEBUG
        DebugLaunch.apply(to: self)
        #endif
    }

    func retry() async {
        comments = nil
        await load()
    }

    /// HN's own count, the same number as on the comments button in the feed. Counting the
    /// loaded tree gave other numbers: Algolia can lag behind HN by a few comments. The tree
    /// is only counted when the story has no count (comments from the Comments feed).
    var commentCount: Int {
        if let count = story.commentCount, count > 0 {
            return count
        }
        return comments.map(CommentTree.readableCount) ?? 0
    }

    func thread(_ id: Int) -> (thread: CommentThread, index: Int)? {
        threadIndex[id].map { (threads[$0], $0) }
    }

    func pages(for thread: CommentThread, key: StoryContent.PaginationKey, paginate: (CommentThread) -> [CommentPage]) -> [CommentPage] {
        if let cached = pagination[thread.id], cached.key == key {
            return cached.pages
        }
        let pages = paginate(thread)
        pagination[thread.id] = (key, pages)
        return pages
    }

    // MARK: Navigation

    func moveThread(by delta: Int) {
        guard let current = currentThreadID.flatMap({ threadIndex[$0] }) else {
            return
        }
        let target = min(max(current + delta, 0), threads.count - 1)
        withAnimation(.snappy) {
            currentThreadID = threads[target].id
        }
    }

    func moveToThread(atStart: Bool) {
        guard let thread = atStart ? threads.first : threads.last else {
            return
        }
        withAnimation(.snappy) {
            currentThreadID = thread.id
        }
    }

    func movePage(by delta: Int) {
        guard let id = currentThreadID else {
            return
        }
        let target = min(max((pageIndex[id] ?? 0) + delta, 0), max((pageCount[id] ?? 1) - 1, 0))
        withAnimation(.snappy) {
            pageIndex[id] = target
        }
    }

    func moveToPage(atStart: Bool) {
        guard let id = currentThreadID else {
            return
        }
        withAnimation(.snappy) {
            pageIndex[id] = atStart ? 0 : max((pageCount[id] ?? 1) - 1, 0)
        }
    }

    /// The pager of a thread reports its page count. A page index beyond it moves to the last
    /// page, so the keys continue from the page on screen.
    func setPageCount(_ count: Int, of id: Int) {
        pageCount[id] = count
        if let index = pageIndex[id], index >= count {
            pageIndex[id] = max(count - 1, 0)
        }
    }
}

/// Full-screen comments. "Pages" works like the feed: up/down for the next top-level thread,
/// left/right through its replies. "List" is the classic threaded list.
struct CommentsScreen: View {
    let story: Story
    @State private var model: CommentsModel
    @AppStorage(Preferences.commentsLayout) private var layout: CommentsLayout = .pages
    @State private var webPage: IdentifiedURL?
    @State private var keys = KeyInterpreter()
    @Environment(\.dismiss) private var dismiss

    init(story: Story) {
        self.story = story
        _model = State(initialValue: CommentsModel(story: story))
    }

    var body: some View {
        NavigationStack {
            Group {
                if let comments = model.comments, !comments.isEmpty {
                    switch layout {
                    case .pages:
                        CommentsPager(model: model, openWeb: { webPage = IdentifiedURL(url: $0) })
                    case .list:
                        CommentsList(model: model)
                    }
                } else if model.comments != nil {
                    ContentUnavailableView("No comments yet", systemImage: "bubble.left.and.bubble.right")
                } else if model.failed {
                    ContentUnavailableView {
                        Label("Could not load the comments", systemImage: "wifi.exclamationmark")
                    } actions: {
                        Button("Try again") {
                            Task { await model.retry() }
                        }
                        .buttonStyle(.glassProminent)
                    }
                } else {
                    ProgressView()
                        .controlSize(.large)
                        .accessibilityLabel("Loading")
                }
            }
            .navigationTitle(model.commentCount.counted("comment", "comments"))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") {
                        dismiss()
                    }
                    .keyboardShortcut(.cancelAction)
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        toggleLayout()
                    } label: {
                        Label(
                            layout == .pages ? "Show as list" : "Show as pages",
                            systemImage: layout == .pages ? CommentsLayout.list.systemImage : CommentsLayout.pages.systemImage
                        )
                    }
                    ShareLink(item: story.discussionURL, subject: Text(story.title), preview: SharePreview("\(story.title) — discussion"))
                }
            }
        }
        // The pages are always dark, like the feed. Without this, the navigation bar follows the
        // system: in light mode the title was black on the dark pages. The list follows the system.
        .preferredColorScheme(layout == .pages ? .dark : nil)
        .task { await model.load() }
        .webSheet($webPage)
        .pagerKeys(isActive: webPage == nil, handle: handleKey)
        #if os(macOS)
        .frame(minWidth: 640, idealWidth: 760, minHeight: 680, idealHeight: 860)
        #endif
    }

    private func toggleLayout() {
        layout = layout == .pages ? .list : .pages
    }

    private func handleKey(_ input: KeyInput, isRepeat: Bool) -> Bool {
        guard let command = keys.command(for: input, isRepeat: isRepeat) else {
            return false
        }
        if case .character("t") = command {
            toggleLayout()
            return true
        }
        if case .character("o") = command {
            webPage = IdentifiedURL(url: story.discussionURL)
            return true
        }
        // SwiftUI's shortcuts for "Close" (Escape) and "Next thread" (n) may not fire while the
        // key view is first responder, so they are handled here too.
        if command == .close {
            dismiss()
            return true
        }
        // In the list, arrows and Space scroll the list as usual.
        guard layout == .pages else {
            if command == .character("n") {
                model.nextThreadRequests += 1
                return true
            }
            return false
        }
        switch command {
        case .next: model.moveThread(by: 1)
        case .previous: model.moveThread(by: -1)
        case .first: model.moveToThread(atStart: true)
        case .last: model.moveToThread(atStart: false)
        case .nextPage: model.movePage(by: 1)
        case .previousPage: model.movePage(by: -1)
        case .firstPage: model.moveToPage(atStart: true)
        case .lastPage: model.moveToPage(atStart: false)
        case .character("g"): break
        case .close, .character: return false
        }
        return true
    }
}

// MARK: - Pages

struct CommentsPager: View {
    @Bindable var model: CommentsModel
    let openWeb: (URL) -> Void

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            Pager(axis: .vertical, ids: model.threads.map(\.id), position: $model.currentThreadID) { id in
                if let (thread, index) = model.thread(id) {
                    ThreadPager(model: model, thread: thread, threadIndex: index, insets: insets, openWeb: openWeb)
                }
            }
            .scrollEdgeEffectHidden(true, for: .all)
            .ignoresSafeArea()
        }
        .background(Color(white: 0.07))
        .environment(\.colorScheme, .dark)
    }
}

/// Where a comment goes on a page. The paginator uses the same numbers.
struct CommentLayout {
    static let headerHeight: CGFloat = 132
    let size: CGSize
    let insets: EdgeInsets

    var columnWidth: CGFloat { min(size.width - 48, ReaderStyle.maxColumnWidth) }
    var topPadding: CGFloat { insets.top + 16 }
    var bottomPadding: CGFloat { insets.bottom + ReaderLayout.actionBarHeight + 8 }
    var textHeight: Double { Double(size.height - topPadding - bottomPadding - Self.headerHeight - 30) * 0.96 }
}

/// One thread: the top-level comment, then each reply, left to right.
struct ThreadPager: View {
    let model: CommentsModel
    let thread: CommentThread
    let threadIndex: Int
    let insets: EdgeInsets
    let openWeb: (URL) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        GeometryReader { proxy in
            let layout = CommentLayout(size: proxy.size, insets: insets)
            let pages = pages(layout: layout)
            let current = min(model.pageIndex[thread.id] ?? 0, max(pages.count - 1, 0))
            ZStack(alignment: .bottom) {
                Pager(axis: .horizontal, ids: Array(pages.indices), position: pageBinding) { index in
                    CommentPageView(page: pages[index], story: model.story, layout: layout)
                }
                CommentsActionBar(
                    threadIndex: threadIndex,
                    threadCount: model.threads.count,
                    pageIndex: current,
                    pageCount: pages.count,
                    commentID: pages.isEmpty ? thread.id : pages[current].entry.id,
                    openWeb: openWeb
                )
                .padding(.horizontal, 16)
                .padding(.bottom, insets.bottom + 8)
            }
            .onAppear { model.setPageCount(pages.count, of: thread.id) }
            // A rotation, a resized window or another text size makes more or fewer pages.
            .onChange(of: pages.count) { _, count in
                model.setPageCount(count, of: thread.id)
            }
        }
    }

    private var pageBinding: Binding<Int?> {
        let id = thread.id
        return Binding(
            get: { model.pageIndex[id] ?? 0 },
            set: { model.pageIndex[id] = $0 ?? 0 }
        )
    }

    private func pages(layout: CommentLayout) -> [CommentPage] {
        let key = StoryContent.PaginationKey(width: layout.size.width, height: layout.size.height, textScale: Double(dynamicTypeSize.hashValue))
        return model.pages(for: thread, key: key) { thread in
            thread.pages(using: ReaderPaginator(pageHeight: layout.textHeight, blockSpacing: ReaderStyle.blockSpacing) { block in
                ReaderStyle.measure(block, width: layout.columnWidth)
            })
        }
    }
}

struct CommentPageView: View {
    let page: CommentPage
    let story: Story
    let layout: CommentLayout

    private var entry: ThreadEntry { page.entry }
    private var isOP: Bool { entry.author != nil && entry.author == story.author }
    private var depthColor: Color { Theme.depthColors[max(entry.depth - 1, 0) % Theme.depthColors.count] }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
                .barTypeSize()
                .frame(height: CommentLayout.headerHeight, alignment: .bottomLeading)
            if entry.isRemoved {
                Text("[deleted]")
                    .font(.system(.body, design: .serif))
                    .foregroundStyle(.tertiary)
            } else {
                VStack(alignment: .leading, spacing: ReaderStyle.blockSpacing) {
                    ForEach(Array(page.blocks.enumerated()), id: \.offset) { _, block in
                        ReaderBlockView(block: block)
                    }
                }
            }
            Spacer(minLength: 0)
            footer
                .barTypeSize()
        }
        .frame(width: layout.columnWidth, alignment: .leading)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, layout.topPadding)
        .padding(.bottom, layout.bottomPadding)
        .background(Color(white: 0.07))
        .overlay(alignment: .leading) {
            if entry.depth > 0 {
                Rectangle()
                    .fill(depthColor.opacity(0.8))
                    .frame(width: 4)
                    .ignoresSafeArea()
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            if entry.depth == 0 {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Comment on", systemImage: "text.bubble")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.hnOrange)
                    Text(story.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 12))
            } else if let parent = entry.parentAuthor {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Reply to \(parent)", systemImage: "arrowshape.turn.up.left")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(depthColor)
                    if let excerpt = entry.parentExcerpt, !excerpt.isEmpty {
                        Text(excerpt)
                            .font(.footnote)
                            .italic()
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 12))
            }
            HStack(spacing: 6) {
                Text(entry.author ?? "[deleted]")
                    .fontWeight(.semibold)
                    .foregroundStyle(isOP ? Color.hnOrange : .primary)
                if isOP {
                    Text("OP")
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(Color.hnOrange)
                }
                if let date = entry.date {
                    Text(date.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated)))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if entry.depth > 0 {
                    Text("Level \(entry.depth + 1)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
            }
            .font(.subheadline)
        }
    }

    @ViewBuilder
    private var footer: some View {
        if page.part < page.partCount - 1 {
            Label("Continues", systemImage: "arrow.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
        } else if entry.depth == 0 && entry.replyCount > 0 {
            Label(entry.replyCount.counted("reply", "replies"), systemImage: "arrow.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.hnOrange)
        }
    }
}

struct CommentsActionBar: View {
    let threadIndex: Int
    let threadCount: Int
    let pageIndex: Int
    let pageCount: Int
    let commentID: Int
    let openWeb: (URL) -> Void

    private var commentURL: URL {
        URL(string: "https://news.ycombinator.com/item?id=\(commentID)")!
    }

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Label("\(threadIndex + 1) / \(threadCount)", systemImage: "text.bubble")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .glassEffect(.regular, in: .capsule)
                    .accessibilityLabel("Thread \(threadIndex + 1) of \(threadCount)")
                    .accessibilityIdentifier("thread-position")
                PageDots(count: pageCount, index: pageIndex, identifier: "reply-indicator")
                ShareLink(item: commentURL) {
                    Image(systemName: "square.and.arrow.up")
                }
                .barIconButton()
                .accessibilityLabel("Share comment")
                Button {
                    openWeb(commentURL)
                } label: {
                    Image(systemName: "safari")
                }
                .barIconButton()
                .accessibilityLabel("Open on Hacker News")
            }
            .frame(maxWidth: 720)
        }
        .barTypeSize()
    }
}

// MARK: - List

/// The classic threaded list. Tap a comment to collapse it; the floating button jumps to the
/// next top-level thread.
struct CommentsList: View {
    let model: CommentsModel
    @State private var collapsed: Set<Int> = []
    @State private var visibleIDs: [Int] = []

    private var rows: [CommentRow] {
        CommentTree.rows(for: model.comments ?? [], collapsed: collapsed)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    header
                    ForEach(rows) { row in
                        CommentRowView(
                            row: row,
                            isOP: row.comment.author == model.story.author && model.story.author != nil,
                            toggle: { toggle(row.comment.id) }
                        )
                        .equatable()
                        .id(row.id)
                    }
                }
                .scrollTargetLayout()
            }
            .onScrollTargetVisibilityChange(idType: Int.self, threshold: 0.1) { ids in
                visibleIDs = ids
            }
            .onChange(of: model.nextThreadRequests) {
                jumpToNextThread(proxy)
            }
            .overlay(alignment: .bottomTrailing) {
                Button {
                    jumpToNextThread(proxy)
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.title3.weight(.semibold))
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .keyboardShortcut("n", modifiers: [])
                .accessibilityLabel("Next thread")
                .padding(20)
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(model.story.title)
                .font(.headline)
            Text(model.story.metaText)
                .accessibilityLabel(model.story.spokenMetaText)
                .font(.caption)
                .foregroundStyle(.secondary)
            if let html = model.story.textHTML, model.story.kind != .comment {
                ForEach(Array(HNHTML.blocks(from: html).enumerated()), id: \.offset) { _, block in
                    Text(block.attributedText)
                        .font(.callout)
                }
                .padding(.top, 6)
            }
        }
        .padding(16)
    }

    private func toggle(_ id: Int) {
        withAnimation(.snappy) {
            if collapsed.contains(id) {
                collapsed.remove(id)
            } else {
                collapsed.insert(id)
            }
        }
    }

    private func jumpToNextThread(_ proxy: ScrollViewProxy) {
        let rows = rows
        let topLevel = rows.filter { $0.depth == 0 }.map(\.id)
        let firstVisible = visibleIDs.compactMap { id in rows.firstIndex { $0.id == id } }.min()
        let currentThread = firstVisible.map { rows[$0].threadID }
        let next: Int?
        if let currentThread, let index = topLevel.firstIndex(of: currentThread) {
            next = topLevel.indices.contains(index + 1) ? topLevel[index + 1] : nil
        } else {
            next = topLevel.first
        }
        if let next {
            withAnimation(.snappy) {
                proxy.scrollTo(next, anchor: .top)
            }
        }
    }
}

struct CommentRowView: View, Equatable {
    let row: CommentRow
    let isOP: Bool
    let toggle: () -> Void

    /// Without `toggle`, which never compares equal: folding a comment must not parse the text of
    /// all other rows again.
    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.row == rhs.row && lhs.isOP == rhs.isOP
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if row.depth > 0 {
                Capsule()
                    .fill(Theme.depthColors[(row.depth - 1) % Theme.depthColors.count].opacity(0.7))
                    .frame(width: 2.5)
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(row.comment.author ?? "[deleted]")
                        .fontWeight(.semibold)
                        .foregroundStyle(isOP ? Color.hnOrange : .primary)
                    if isOP {
                        Text("OP")
                            .font(.caption2.weight(.heavy))
                            .foregroundStyle(Color.hnOrange)
                    }
                    if let date = row.comment.date {
                        Text(date.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated)))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if row.isCollapsed {
                        Text("+\(row.comment.descendantCount)")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(.quaternary, in: .capsule)
                            .accessibilityLabel(row.comment.descendantCount.counted("reply", "replies"))
                    }
                }
                .font(.footnote)
                // VoiceOver cannot see that a tap on the row folds it, or how deep it sits.
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityValue("Level \(row.depth + 1), \(row.isCollapsed ? "collapsed" : "expanded")")
                .accessibilityAction(.default, toggle)

                if !row.isCollapsed {
                    if row.comment.isRemoved {
                        Text("[deleted]")
                            .foregroundStyle(.tertiary)
                    } else {
                        ForEach(Array(HNHTML.blocks(from: row.comment.textHTML ?? "").enumerated()), id: \.offset) { _, block in
                            Text(block.attributedText)
                                .font(block.kind == .code ? .system(.footnote, design: .monospaced) : .callout)
                                .italic(block.kind == .quote)
                                .foregroundStyle(block.kind == .quote ? .secondary : .primary)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
        }
        .padding(.leading, 16 + CGFloat(max(row.depth - 1, 0)) * 12)
        .padding(.trailing, 16)
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            if row.depth == 0 {
                Divider().padding(.leading, 16)
            }
        }
        .contentShape(.rect)
        .onTapGesture(perform: toggle)
    }
}
