import Foundation

/// A run of inline text with simple formatting.
public struct TextRun: Codable, Hashable, Sendable {
    public var text: String
    public var bold: Bool
    public var italic: Bool
    public var code: Bool
    public var link: String?

    public init(text: String, bold: Bool = false, italic: Bool = false, code: Bool = false, link: String? = nil) {
        self.text = text
        self.bold = bold
        self.italic = italic
        self.code = code
        self.link = link
    }

    enum CodingKeys: String, CodingKey {
        case text, bold, italic, code, link
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        text = try container.decode(String.self, forKey: .text)
        bold = try container.decodeIfPresent(Bool.self, forKey: .bold) ?? false
        italic = try container.decodeIfPresent(Bool.self, forKey: .italic) ?? false
        code = try container.decodeIfPresent(Bool.self, forKey: .code) ?? false
        link = try container.decodeIfPresent(String.self, forKey: .link)
    }

    func hasSameStyle(as other: TextRun) -> Bool {
        bold == other.bold && italic == other.italic && code == other.code && link == other.link
    }
}

/// One block of a readable article. The reader extractor (Readability.js in a hidden web view)
/// and the HN HTML parser both produce these, so articles and Ask HN posts render the same way.
public struct ReaderBlock: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Hashable, Sendable {
        case heading
        case paragraph
        case quote
        case code
        case listItem
        case image
    }

    public var kind: Kind
    /// Heading level (1–6) or list nesting depth.
    public var level: Int?
    public var runs: [TextRun]
    public var src: String?
    public var alt: String?

    public init(kind: Kind, level: Int? = nil, runs: [TextRun] = [], src: String? = nil, alt: String? = nil) {
        self.kind = kind
        self.level = level
        self.runs = runs
        self.src = src
        self.alt = alt
    }

    enum CodingKeys: String, CodingKey {
        case kind, level, runs, src, alt
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(Kind.self, forKey: .kind)
        level = try container.decodeIfPresent(Int.self, forKey: .level)
        runs = try container.decodeIfPresent([TextRun].self, forKey: .runs) ?? []
        src = try container.decodeIfPresent(String.self, forKey: .src)
        alt = try container.decodeIfPresent(String.self, forKey: .alt)
    }

    public var plainText: String {
        kind == .image ? (alt ?? "") : runs.map(\.text).joined()
    }

    /// The image to show, or nil for images the reader skips (see `isUnshowableImage`).
    public var imageURL: URL? {
        guard kind == .image, let src, let url = URL(string: src), ["http", "https"].contains(url.scheme?.lowercased()),
              !Self.isUnshowableImage(url)
        else {
            return nil
        }
        return url
    }

    /// Hosts that serve status badges ("build passing", "License: MIT").
    static let badgeHosts: Set<String> = ["img.shields.io", "badgen.net", "flat.badgen.net", "badge.fury.io", "badges.gitter.im"]

    /// SVG images (the app's image view cannot draw them) and status badges. As a page of
    /// their own they showed only a broken-image icon, for example in GitHub READMEs.
    static func isUnshowableImage(_ url: URL) -> Bool {
        let original = githubProxyOriginal(url) ?? url
        return original.pathExtension.lowercased() == "svg" || badgeHosts.contains(original.host()?.lowercased() ?? "")
    }

    /// GitHub shows README images through `camo.githubusercontent.com/<signature>/<hex>`,
    /// where the last part is the original image URL in hexadecimal.
    static func githubProxyOriginal(_ url: URL) -> URL? {
        guard url.host()?.lowercased() == "camo.githubusercontent.com" else {
            return nil
        }
        let hex = Array(url.lastPathComponent.utf8)
        guard !hex.isEmpty, hex.count.isMultiple(of: 2) else {
            return nil
        }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(hex.count / 2)
        for index in stride(from: 0, to: hex.count, by: 2) {
            guard let byte = UInt8(String(decoding: hex[index...index + 1], as: UTF8.self), radix: 16) else {
                return nil
            }
            bytes.append(byte)
        }
        return String(bytes: bytes, encoding: .utf8).flatMap { URL(string: $0) }
    }

    /// The block's text with bold, italic, code and links as SwiftUI-friendly attributes.
    public var attributedText: AttributedString {
        var result = AttributedString()
        for run in runs {
            var part = AttributedString(run.text)
            var intent: InlinePresentationIntent = []
            if run.bold || kind == .heading {
                intent.insert(.stronglyEmphasized)
            }
            if run.italic {
                intent.insert(.emphasized)
            }
            if run.code {
                intent.insert(.code)
            }
            if !intent.isEmpty {
                part.inlinePresentationIntent = intent
            }
            if let link = run.link, let url = URL(string: link) {
                part.link = url
            }
            result.append(part)
        }
        return result
    }

    /// Merges neighbouring runs that share a style.
    public static func merged(_ runs: [TextRun]) -> [TextRun] {
        var merged: [TextRun] = []
        for run in runs where !run.text.isEmpty {
            if let last = merged.last, last.hasSameStyle(as: run) {
                merged[merged.count - 1].text += run.text
            } else {
                merged.append(run)
            }
        }
        return merged
    }
}

/// The readable version of a web page.
public struct ReaderDocument: Codable, Hashable, Sendable {
    public var title: String?
    public var byline: String?
    public var siteName: String?
    public var excerpt: String?
    public var leadImage: String?
    public var blocks: [ReaderBlock]

    public init(
        title: String? = nil,
        byline: String? = nil,
        siteName: String? = nil,
        excerpt: String? = nil,
        leadImage: String? = nil,
        blocks: [ReaderBlock]
    ) {
        self.title = title
        self.byline = byline
        self.siteName = siteName
        self.excerpt = excerpt
        self.leadImage = leadImage
        self.blocks = blocks
    }

    public var plainText: String {
        blocks.filter { $0.kind != .image }.map(\.plainText).joined(separator: "\n\n")
    }

    /// The blocks to page through: without leading blocks that only repeat the title or the
    /// byline, which Readability sometimes keeps from the page header. "By Emma Roth" repeats
    /// the byline "Emma Roth": Readability takes the byline from the page's metadata and then
    /// leaves the visible byline line in the article.
    public var bodyBlocks: [ReaderBlock] {
        let repeats = Set([title, byline].compactMap { $0.map(Self.headerKey) }.filter { !$0.isEmpty })
        return Array(blocks.drop { block in
            block.kind != .image && repeats.contains(Self.headerKey(block.plainText))
        })
    }

    /// Text for comparing header lines: lowercased, single spaces, without a leading "by" and
    /// without punctuation at the ends.
    static func headerKey(_ text: String) -> String {
        var words = text.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        if words.first?.trimmingCharacters(in: .punctuationCharacters) == "by" {
            words.removeFirst()
        }
        return words.joined(separator: " ").trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
    }

    public var wordCount: Int {
        plainText.split(whereSeparator: \.isWhitespace).count
    }

    /// The line above the first article page: site · author · reading time. The author is left
    /// out when it only repeats the site name, as on many personal blogs.
    public func headerLine(fallbackSiteName: String?) -> String {
        let site = [siteName, fallbackSiteName]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty }
        var author = byline?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let name = author, name.isEmpty || site.map({ Self.headerKey($0) == Self.headerKey(name) }) == true {
            author = nil
        }
        let minutes = max(1, wordCount / 230)
        return [site, author, "\(minutes) min read"].compactMap { $0 }.joined(separator: " · ")
    }

    public var leadImageURL: URL? {
        leadImage.flatMap(URL.init(string:)).flatMap { ["http", "https"].contains($0.scheme?.lowercased()) ? $0 : nil }
    }

    /// Decodes the JSON string that the reader extractor script returns.
    public static func decode(json: String) throws -> ReaderDocument {
        try JSONDecoder().decode(ReaderDocument.self, from: Data(json.utf8))
    }
}
