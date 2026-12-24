import SwiftUI
#if canImport(UIKit)
import UIKit
typealias PlatformFont = UIFont
#else
import AppKit
typealias PlatformFont = NSFont
#endif

extension Color {
    /// Hacker News orange (#FF6600).
    static let hnOrange = Color(red: 1, green: 0.4, blue: 0)
}

enum Theme {
    /// A stable hue for a domain, so the same site always gets the same cover colours.
    static func hue(for text: String) -> Double {
        var hash: UInt32 = 5381
        for byte in text.utf8 {
            hash = (hash &<< 5) &+ hash &+ UInt32(byte)
        }
        return Double(hash % 360) / 360
    }

    static func coverGradient(for key: String) -> LinearGradient {
        let hue = hue(for: key)
        return LinearGradient(
            colors: [
                Color(hue: hue, saturation: 0.75, brightness: 0.55),
                Color(hue: (hue + 0.08).truncatingRemainder(dividingBy: 1), saturation: 0.85, brightness: 0.22),
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static let depthColors: [Color] = [.hnOrange, .blue, .green, .purple, .pink, .teal, .yellow]
}

extension View {
    /// For the header and the action bars, and for the small lines in the fixed space around a
    /// page: like the system's own bars, their text stops growing at the largest standard size.
    /// With the accessibility sizes the bars ran off the screen and covered the page.
    func barTypeSize() -> some View {
        dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    /// A round glass button in a bar. With the accessibility text sizes, holding it shows it large
    /// (the system does the same for its bars).
    func barIconButton() -> some View {
        buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityShowsLargeContentViewer()
    }

    /// Pages never scroll. When this view is too tall for its page at the reader's text size, it
    /// uses the largest smaller size that fits (at least `xxxLarge`).
    func typeSizeThatFits() -> some View {
        ViewThatFits(in: .vertical) { typeSizeSteps() }
    }

    /// The steps of `typeSizeThatFits`, for a `ViewThatFits` that has other choices too.
    @ViewBuilder
    func typeSizeSteps() -> some View {
        self
        dynamicTypeSize(...DynamicTypeSize.accessibility3)
        dynamicTypeSize(...DynamicTypeSize.accessibility1)
        barTypeSize()
    }
}

/// Fonts and metrics of reader pages. The paginator measures with exactly these fonts, so a
/// page holds what fits on screen.
enum ReaderStyle {
    static let blockSpacing: CGFloat = 14
    static let lineSpacing: CGFloat = 4
    static let maxColumnWidth: CGFloat = 640
    static let listIndent: CGFloat = 18
    static let quoteIndent: CGFloat = 15
    static let codePadding: CGFloat = 10

    static func font(for block: ReaderBlock) -> PlatformFont {
        switch block.kind {
        case .heading:
            return bold(preferred((block.level ?? 2) <= 2 ? .title2 : .title3))
        case .code:
            let size = preferred(.callout).pointSize
            return PlatformFont.monospacedSystemFont(ofSize: size, weight: .regular)
        case .quote, .paragraph, .listItem, .image:
            return serif(preferred(.body))
        }
    }

    static func swiftUIFont(for block: ReaderBlock) -> Font {
        Font(font(for: block) as CTFont)
    }

    /// Horizontal space the block's text loses to indents and padding.
    static func inset(for block: ReaderBlock) -> CGFloat {
        switch block.kind {
        case .listItem: listIndent * CGFloat(max(block.level ?? 1, 1))
        case .quote: quoteIndent
        case .code: codePadding * 2
        default: 0
        }
    }

    static func measure(_ block: ReaderBlock, width: CGFloat) -> Double {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        let text = NSAttributedString(
            string: block.plainText,
            attributes: [.font: font(for: block), .paragraphStyle: paragraph]
        )
        let rect = text.boundingRect(
            with: CGSize(width: max(width - inset(for: block), 40), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        let padding = block.kind == .code ? codePadding * 2 : 0
        return Double(ceil(rect.height) + padding)
    }

    private static func preferred(_ style: PlatformFont.TextStyle) -> PlatformFont {
        PlatformFont.preferredFont(forTextStyle: style)
    }

    private static func serif(_ font: PlatformFont) -> PlatformFont {
        #if canImport(UIKit)
        guard let descriptor = font.fontDescriptor.withDesign(.serif) else {
            return font
        }
        return PlatformFont(descriptor: descriptor, size: font.pointSize)
        #else
        guard let descriptor = font.fontDescriptor.withDesign(.serif) else {
            return font
        }
        return PlatformFont(descriptor: descriptor, size: font.pointSize) ?? font
        #endif
    }

    private static func bold(_ font: PlatformFont) -> PlatformFont {
        #if canImport(UIKit)
        guard let descriptor = font.fontDescriptor.withSymbolicTraits(.traitBold) else {
            return font
        }
        return PlatformFont(descriptor: descriptor, size: font.pointSize)
        #else
        let descriptor = font.fontDescriptor.withSymbolicTraits(.bold)
        return PlatformFont(descriptor: descriptor, size: font.pointSize) ?? font
        #endif
    }
}

extension Story {
    /// "nextcloud.com · ▲ 198 · 81 comments · e12e · 3h"
    var metaText: String { metaText(points: { "▲ \($0)" }) }

    /// `metaText` for VoiceOver, which reads "▲" as "black up-pointing triangle".
    var spokenMetaText: String { metaText(points: { $0.counted("point", "points") }) }

    private func metaText(points format: (Int) -> String) -> String {
        var parts: [String] = []
        if let domain {
            parts.append(domain)
        }
        if let points {
            parts.append(format(points))
        }
        if let commentCount, commentCount > 0 {
            parts.append(commentCount.counted("comment", "comments"))
        }
        if let author {
            parts.append(author)
        }
        parts.append(date.formatted(.relative(presentation: .numeric, unitsStyle: .abbreviated)))
        return parts.joined(separator: " · ")
    }

    var kindLabel: String? {
        switch kind {
        case .ask: title.hasPrefix("Tell HN") ? "Tell HN" : "Ask HN"
        case .show: "Show HN"
        case .job: "Job"
        case .poll: "Poll"
        case .comment: "Comment"
        case .story: nil
        }
    }

    /// The title without the "Ask HN:" style prefix that the badge already shows.
    var displayTitle: String {
        for prefix in ["Ask HN:", "Tell HN:", "Show HN:"] where title.hasPrefix(prefix) {
            return String(title.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        }
        return title
    }

    /// The parent story of a comment, as far as the comment knows it.
    var discussionStory: Story {
        guard kind == .comment, let storyID else {
            return self
        }
        return Story(id: storyID, kind: .story, title: storyTitle ?? "Discussion", url: url, date: date)
    }
}
