import SwiftUI

/// One screen of an article. It never scrolls: the paginator made sure the blocks fit.
struct ReaderTextPage: View {
    let blocks: [ReaderBlock]
    let header: String?
    let footer: String
    let insets: EdgeInsets

    var body: some View {
        GeometryReader { proxy in
            let layout = ReaderLayout(size: proxy.size, insets: insets)
            VStack(alignment: .leading, spacing: ReaderStyle.blockSpacing) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    ReaderBlockView(block: block)
                }
            }
            .frame(width: layout.columnWidth, alignment: .topLeading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, layout.topPadding)
            .overlay(alignment: .top) {
                if let header {
                    Text(header)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(width: layout.columnWidth, alignment: .leading)
                        .padding(.top, layout.topPadding - 26)
                }
            }
            .overlay(alignment: .bottom) {
                Text(footer)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .padding(.bottom, layout.bottomPadding + 4)
            }
        }
        .background(Color(white: 0.07))
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }
}

struct ReaderBlockView: View {
    let block: ReaderBlock

    var body: some View {
        switch block.kind {
        case .heading:
            text
                .padding(.top, 2)
        case .paragraph:
            text
        case .listItem:
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("•")
                    .font(ReaderStyle.swiftUIFont(for: block))
                    .foregroundStyle(Color.hnOrange)
                text
            }
            .padding(.leading, ReaderStyle.listIndent * CGFloat(max((block.level ?? 1) - 1, 0)))
        case .quote:
            text
                .italic()
                .foregroundStyle(.secondary)
                .padding(.leading, ReaderStyle.quoteIndent - 3)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(Color.hnOrange)
                        .frame(width: 3)
                }
        case .code:
            text
                .padding(ReaderStyle.codePadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.08), in: .rect(cornerRadius: 10))
        case .image:
            EmptyView()
        }
    }

    private var text: some View {
        Text(block.attributedText)
            .font(ReaderStyle.swiftUIFont(for: block))
            .lineSpacing(ReaderStyle.lineSpacing)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// An image from the article, on a page of its own like a carousel photo.
struct ReaderImagePage: View {
    let block: ReaderBlock
    let insets: EdgeInsets

    var body: some View {
        VStack(spacing: 14) {
            AsyncImage(url: block.imageURL) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFit()
                        .clipShape(.rect(cornerRadius: 16))
                case .failure:
                    Image(systemName: "photo")
                        .font(.largeTitle)
                        .foregroundStyle(.tertiary)
                default:
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let alt = block.alt, !alt.isEmpty {
                Text(alt)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .frame(maxWidth: ReaderStyle.maxColumnWidth)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, insets.top + ReaderLayout.headerHeight)
        .padding(.bottom, insets.bottom + ReaderLayout.actionBarHeight + 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }
}

/// Shown while the reader is loading, or when a page has no readable article.
struct ReaderStatusPage: View {
    let content: StoryContent
    let insets: EdgeInsets
    let actions: StoryActions

    var body: some View {
        VStack(spacing: 16) {
            switch content.reader {
            case .idle, .loading:
                ProgressView()
                    .controlSize(.large)
                Text("Opening the article…")
                    .foregroundStyle(.secondary)
            case .failed:
                message(
                    icon: "wifi.exclamationmark",
                    title: "Could not open the article",
                    detail: "The page did not load. Check the connection and try again."
                )
                Button("Try again", systemImage: "arrow.clockwise") {
                    Task { await content.activate() }
                }
                .buttonStyle(.glassProminent)
                openWebsiteButton
                    .buttonStyle(.glass)
            case .loaded, .unavailable:
                message(
                    icon: "doc.text.magnifyingglass",
                    title: "No reader view for this page",
                    detail: "Some pages are apps, videos, PDFs or behind a login."
                )
                openWebsiteButton
                    .buttonStyle(.glassProminent)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.07))
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private func message(icon: String, title: String, detail: String) -> some View {
        Image(systemName: icon)
            .font(.system(size: 44))
            .foregroundStyle(.secondary)
        Text(title)
            .font(.headline)
        Text(detail)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }

    @ViewBuilder
    private var openWebsiteButton: some View {
        if let url = content.story.url {
            Button("Open website", systemImage: "safari") {
                actions.openWeb(url)
            }
        }
    }
}

/// The on-device TL;DR: the article and what HN thinks about it.
struct SummaryPage: View {
    let content: StoryContent
    let insets: EdgeInsets

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("TL;DR", systemImage: "sparkles")
                .font(.title.weight(.bold))
                .foregroundStyle(Color.hnOrange)

            // Pages never scroll, so long summaries get fewer bullets or a smaller font.
            ViewThatFits(in: .vertical) {
                sections(maxBullets: 4, font: .callout)
                sections(maxBullets: 3, font: .callout)
                sections(maxBullets: 3, font: .footnote)
                sections(maxBullets: 2, font: .footnote)
            }
            Spacer(minLength: 0)
            Text("Made on this device with Apple Intelligence. It can be wrong.")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: ReaderStyle.maxColumnWidth, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, insets.top + ReaderLayout.headerHeight + 8)
        .padding(.bottom, insets.bottom + ReaderLayout.actionBarHeight + 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.07))
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }

    private func sections(maxBullets: Int, font: Font) -> some View {
        VStack(alignment: .leading, spacing: 22) {
            if content.story.url != nil || content.story.textHTML != nil {
                section("The article", state: content.articleSummary, waitingFor: content.isReaderPending, hasInput: content.document != nil, maxBullets: maxBullets, font: font)
            }
            if (content.story.commentCount ?? 0) > 0 {
                section("What HN says", state: content.discussionSummary, waitingFor: content.comments == nil && !content.commentsFailed, hasInput: content.comments?.isEmpty == false, maxBullets: maxBullets, font: font)
            }
        }
    }

    @ViewBuilder
    private func section(_ title: String, state: StoryContent.SummaryState, waitingFor: Bool, hasInput: Bool, maxBullets: Int, font: Font) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.caption.weight(.heavy))
                .tracking(1)
                .foregroundStyle(.secondary)
            switch state {
            case .done(let bullets):
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(bullets.prefix(maxBullets).enumerated()), id: \.offset) { _, bullet in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Circle().fill(Color.hnOrange).frame(width: 6, height: 6)
                            Text(bullet)
                                .font(font)
                                .lineLimit(4)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            case .failed:
                Text("Could not summarize this one.")
                    .foregroundStyle(.secondary)
            case .idle where !waitingFor && (content.hasSummarized || !hasInput):
                Text("Nothing to summarize.")
                    .foregroundStyle(.secondary)
            case .idle, .working:
                HStack(spacing: 10) {
                    ProgressView()
                    Text(waitingFor ? "Reading…" : "Summarizing on this device…")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// The last page: the top comments, and a button for the whole thread.
struct DiscussionPage: View {
    let content: StoryContent
    let insets: EdgeInsets
    let actions: StoryActions

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Top comments", systemImage: "bubble.left.and.bubble.right")
                .font(.title2.weight(.bold))
            if let comments = content.comments {
                ForEach(comments.filter { !$0.isRemoved }.prefix(3)) { comment in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(comment.author ?? "")
                                .fontWeight(.semibold)
                                .foregroundStyle(comment.author == content.story.author ? Color.hnOrange : .primary)
                            if comment.descendantCount > 0 {
                                Text("· \(comment.descendantCount) replies")
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .font(.footnote)
                        Text(HNHTML.plainText(from: comment.textHTML ?? ""))
                            .font(.system(.callout, design: .serif))
                            .lineLimit(5)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 16))
                }
            } else if content.commentsFailed {
                Text("Could not load the comments.")
                    .foregroundStyle(.secondary)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity)
            }
            Spacer(minLength: 0)
            Button {
                actions.openComments(content.story)
            } label: {
                Label("Read all \(content.story.commentCount ?? 0) comments", systemImage: "text.bubble")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
        }
        .frame(maxWidth: ReaderStyle.maxColumnWidth)
        .padding(.horizontal, 20)
        .padding(.top, insets.top + ReaderLayout.headerHeight + 4)
        .padding(.bottom, insets.bottom + ReaderLayout.actionBarHeight + 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(white: 0.07))
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }
}

/// After the last story of a batch: a clear end, and an explicit choice to continue.
struct CaughtUpPage: View {
    let model: FeedModel

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: model.feed == .saved && model.stories.isEmpty ? "bookmark" : "checkmark.circle")
                .font(.system(size: 64, weight: .light))
                .foregroundStyle(Color.hnOrange)
            Text(title)
                .font(.title.weight(.bold))
            Text(summary)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let check = model.newStoryCheck {
                newStories(check)
            }

            VStack(spacing: 10) {
                if model.canLoadMore {
                    Button {
                        Task { await model.loadMore() }
                    } label: {
                        Label(model.isLoadingMore ? "Loading…" : "Load \(FeedModel.batchSize) more", systemImage: "arrow.down")
                            .frame(maxWidth: 260)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(model.isLoadingMore)
                }
                if model.loadMoreFailed {
                    Label("Could not load more. Check the connection and try again.", systemImage: "wifi.exclamationmark")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                if model.hiddenSeenCount > 0 {
                    Button {
                        Task { await model.reload(includingSeen: true) }
                    } label: {
                        Text("Show \(model.hiddenSeenCount) \(model.hiddenSeenCount == 1 ? "story" : "stories") you have seen")
                            .frame(maxWidth: 260)
                    }
                    .buttonStyle(.glass)
                }
                Button {
                    Task { await model.reload() }
                } label: {
                    Text("Check for new stories")
                        .frame(maxWidth: 260)
                }
                .buttonStyle(.glass)
            }
            .controlSize(.large)
            .padding(.top, 8)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .environment(\.colorScheme, .dark)
    }

    private var title: String {
        model.feed == .saved && model.stories.isEmpty ? "Nothing saved yet" : "You're all caught up"
    }

    /// The answer to "did I miss something?", so nobody has to reload just in case.
    private func newStories(_ check: FeedModel.NewStoryCheck) -> some View {
        let first = "the first \(FeedModel.batchSize) of \(model.feed.title)"
        let text = switch check.count {
        case 0: "Nothing new in \(first)"
        case 1: "1 new story in \(first)"
        default: "\(check.count) new stories in \(first)"
        }
        let hasNew = check.count > 0
        return VStack(spacing: 4) {
            Label(text, systemImage: hasNew ? "sparkle" : "checkmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(hasNew ? Color.hnOrange : Color.secondary)
            Text("Checked at \(check.checkedAt.formatted(date: .omitted, time: .shortened))")
                .font(.footnote)
                .foregroundStyle(.tertiary)
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("new-story-check")
    }

    private var summary: String {
        let count = model.stories.count
        if model.feed == .saved {
            return count == 0
                ? "Tap the bookmark on a story, or press s, to keep it here."
                : "That was all \(count) saved \(count == 1 ? "story" : "stories")."
        }
        let unit = model.feed == .comments ? "comments" : "stories"
        return "That was \(count) \(unit) in \(model.feed.title).\nTake a break, or keep going on purpose."
    }
}
