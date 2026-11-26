import SwiftUI

/// The first page of a story: its preview image (or a cover made from the site's colours),
/// the title and the meta line, like a Reel's caption.
struct CoverPage: View {
    let content: StoryContent
    let insets: EdgeInsets

    private var story: Story { content.story }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottomLeading) {
                background
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()

                if let previewURL = content.previewURL {
                    AsyncImage(url: previewURL) { image in
                        image
                            .resizable()
                            .scaledToFit()
                            .clipShape(.rect(cornerRadius: 22))
                            .shadow(color: .black.opacity(0.5), radius: 24, y: 10)
                    } placeholder: {
                        Color.clear
                    }
                    .frame(maxWidth: min(proxy.size.width - 40, 720), maxHeight: proxy.size.height * 0.42)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                    .padding(.bottom, proxy.size.height * 0.22)
                    .padding(.top, insets.top + 40)
                } else {
                    placeholderArt(size: proxy.size)
                }

                LinearGradient(colors: [.clear, .black.opacity(0.55), .black.opacity(0.9)], startPoint: .top, endPoint: .bottom)
                    .frame(height: proxy.size.height * 0.5)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .allowsHitTesting(false)

                caption
                    .frame(maxWidth: 720, alignment: .leading)
                    .padding(.horizontal, 22)
                    .padding(.bottom, insets.bottom + ReaderLayout.actionBarHeight + 8)
            }
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private var background: some View {
        if let previewURL = content.previewURL {
            AsyncImage(url: previewURL) { image in
                image
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 60)
                    .overlay(Color.black.opacity(0.35))
            } placeholder: {
                Theme.coverGradient(for: story.domain ?? story.title)
            }
        } else {
            Theme.coverGradient(for: story.domain ?? story.title)
        }
    }

    /// No preview image: a large monogram of the site, or the start of the post's text.
    @ViewBuilder
    private func placeholderArt(size: CGSize) -> some View {
        if story.url == nil, let html = story.textHTML {
            Text(HNHTML.plainText(from: html))
                .font(.system(.title3, design: .serif))
                .foregroundStyle(.white.opacity(0.85))
                .lineLimit(9)
                .frame(maxWidth: min(size.width - 56, 640), alignment: .leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .padding(.bottom, size.height * 0.28)
                .padding(.top, insets.top + 60)
        } else {
            Text(monogram)
                .font(.system(size: min(size.width, size.height) * 0.55, weight: .black, design: .rounded))
                .foregroundStyle(.white.opacity(0.12))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, size.height * 0.2)
                .accessibilityHidden(true)
        }
    }

    private var monogram: String {
        (story.domain ?? story.title).prefix(1).uppercased()
    }

    private var caption: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let label = story.kindLabel {
                Text(label.uppercased())
                    .font(.caption.weight(.heavy))
                    .tracking(1)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.hnOrange, in: .capsule)
            }
            Text(story.displayTitle)
                .font(.title.weight(.bold))
                .lineLimit(6)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
            Text(story.metaText)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(2)
        }
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.4), radius: 8)
    }
}

/// A page of the Comments feed: one comment, big, with the story it belongs to.
struct CommentCardPage: View {
    let story: Story
    let insets: EdgeInsets
    let actions: StoryActions

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Button {
                actions.openComments(story)
            } label: {
                Label(story.storyTitle ?? "Open thread", systemImage: "arrow.turn.down.right")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.hnOrange)

            ViewThatFits(in: .vertical) {
                commentText(font: .system(.title3, design: .serif))
                commentText(font: .system(.body, design: .serif))
                commentText(font: .system(.callout, design: .serif))
                    .lineLimit(8)
            }

            Text([story.author, story.date.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated))].compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(24)
        .frame(maxWidth: 680, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 28))
        .padding(.horizontal, 16)
        .padding(.top, insets.top + ReaderLayout.headerHeight)
        .padding(.bottom, insets.bottom + ReaderLayout.actionBarHeight)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.coverGradient(for: story.storyTitle ?? story.title).ignoresSafeArea())
        .environment(\.colorScheme, .dark)
    }

    private func commentText(font: Font) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(HNHTML.blocks(from: story.textHTML ?? "").enumerated()), id: \.offset) { _, block in
                Text(block.attributedText)
                    .font(block.kind == .code ? .system(.footnote, design: .monospaced) : font)
                    .italic(block.kind == .quote)
                    .opacity(block.kind == .quote ? 0.75 : 1)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
