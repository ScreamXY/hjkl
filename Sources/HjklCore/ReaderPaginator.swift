import Foundation

/// One horizontal page of an article.
public enum ReaderPage: Hashable, Sendable {
    case text([ReaderBlock])
    case image(ReaderBlock)
}

/// Splits an article into screen-sized pages, like a book. Pages never scroll, so a vertical
/// swipe always means "next story" and a horizontal swipe always means "next page".
///
/// The caller measures text, because only the app knows the fonts. Long paragraphs are split
/// between words, code blocks between lines; a heading never ends a page.
public struct ReaderPaginator {
    public var pageHeight: Double
    public var blockSpacing: Double
    public var maxImagePages: Int
    /// Height of a block at the page width.
    public var measure: (ReaderBlock) -> Double

    public init(pageHeight: Double, blockSpacing: Double = 14, maxImagePages: Int = 8, measure: @escaping (ReaderBlock) -> Double) {
        self.pageHeight = pageHeight
        self.blockSpacing = blockSpacing
        self.maxImagePages = maxImagePages
        self.measure = measure
    }

    public func pages(for blocks: [ReaderBlock]) -> [ReaderPage] {
        var pages: [ReaderPage] = []
        var current: [ReaderBlock] = []
        var used = 0.0
        var imagePages = 0

        func flush(carryHeading: Bool) {
            var carried: ReaderBlock?
            if carryHeading, current.count > 1, current.last?.kind == .heading {
                carried = current.removeLast()
            }
            if !current.isEmpty {
                pages.append(.text(current))
            }
            current = []
            used = 0
            if let carried {
                current = [carried]
                used = measure(carried)
            }
        }

        for block in blocks {
            if block.kind == .image {
                guard block.imageURL != nil, imagePages < maxImagePages else {
                    continue
                }
                flush(carryHeading: false)
                pages.append(.image(block))
                imagePages += 1
                continue
            }
            guard !block.plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                continue
            }
            var pending = block
            while true {
                let gap = current.isEmpty ? 0 : blockSpacing
                // Measuring text is the slow part of paging: once per try.
                let height = measure(pending)
                if used + gap + height <= pageHeight {
                    current.append(pending)
                    used += gap + height
                    break
                }
                let available = pageHeight - used - gap
                if pending.kind != .heading, let (head, tail) = split(pending, toFit: available) {
                    current.append(head)
                    flush(carryHeading: false)
                    pending = tail
                    continue
                }
                if current.isEmpty {
                    // Taller than a page and cannot be split: give it a page of its own.
                    current.append(pending)
                    flush(carryHeading: false)
                    break
                }
                flush(carryHeading: true)
            }
        }
        flush(carryHeading: false)
        return pages
    }

    /// The longest leading part of `block` that fits into `height`, and the rest.
    func split(_ block: ReaderBlock, toFit height: Double) -> (ReaderBlock, ReaderBlock)? {
        let tokens = Self.tokens(of: block)
        guard tokens.count > 1, height > 0 else {
            return nil
        }
        var low = 0
        var high = tokens.count - 1
        while low < high {
            let mid = (low + high + 1) / 2
            if measure(Self.block(like: block, tokens: tokens[..<mid])) <= height {
                low = mid
            } else {
                high = mid - 1
            }
        }
        guard low > 0 else {
            return nil
        }
        return (Self.block(like: block, tokens: tokens[..<low]), Self.block(like: block, tokens: tokens[low...]))
    }

    /// Words with their trailing spaces (or lines, for code), each with the style of its run.
    static func tokens(of block: ReaderBlock) -> [TextRun] {
        var tokens: [TextRun] = []
        for run in block.runs {
            var token = ""
            for character in run.text {
                token.append(character)
                let isBoundary = block.kind == .code ? character == "\n" : character.isWhitespace
                if isBoundary {
                    tokens.append(TextRun(text: token, bold: run.bold, italic: run.italic, code: run.code, link: run.link))
                    token = ""
                }
            }
            if !token.isEmpty {
                tokens.append(TextRun(text: token, bold: run.bold, italic: run.italic, code: run.code, link: run.link))
            }
        }
        return tokens
    }

    static func block(like block: ReaderBlock, tokens: ArraySlice<TextRun>) -> ReaderBlock {
        var runs = ReaderBlock.merged(Array(tokens))
        if let last = runs.indices.last {
            runs[last].text = String(runs[last].text.reversed().drop { $0.isWhitespace }.reversed())
        }
        return ReaderBlock(kind: block.kind, level: block.level, runs: runs)
    }
}
