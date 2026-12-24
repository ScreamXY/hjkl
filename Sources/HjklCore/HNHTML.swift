import Foundation

/// Parses the small HTML subset that Hacker News uses in comments and text posts:
/// `<p>` between paragraphs, `<i>`, `<a href>`, `<pre><code>` and character entities.
/// Paragraphs that start with ">" are shown as quotes, as HN users write them.
public enum HNHTML {
    public static func blocks(from html: String) -> [ReaderBlock] {
        var parser = Parser()
        parser.parse(html)
        return parser.blocks
    }

    public static func plainText(from html: String) -> String {
        blocks(from: html).map(\.plainText).joined(separator: "\n\n")
    }

    /// Decodes named and numeric character references, e.g. `&#x27;`, `&#x2F;`, `&amp;`.
    public static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else {
            return text
        }
        var result = ""
        var index = text.startIndex
        while index < text.endIndex {
            let character = text[index]
            guard character == "&",
                  let semicolon = text[index...].prefix(12).firstIndex(of: ";")
            else {
                result.append(character)
                index = text.index(after: index)
                continue
            }
            let entity = String(text[text.index(after: index)..<semicolon])
            if let decoded = decode(entity: entity) {
                result.append(decoded)
                index = text.index(after: semicolon)
            } else {
                result.append(character)
                index = text.index(after: index)
            }
        }
        return result
    }

    /// Every run of whitespace as one space. Scans by hand, like `attribute(_:in:)`: they run for
    /// every text and link of every comment, and regexes took most of the parsing time.
    static func collapsingWhitespace(_ text: String) -> String {
        var result = ""
        result.reserveCapacity(text.utf8.count)
        var isInWhitespace = false
        for character in text {
            if !character.isWhitespace {
                result.append(character)
                isInWhitespace = false
            } else if !isInWhitespace {
                result.append(" ")
                isInWhitespace = true
            }
        }
        return result
    }

    /// The value of an attribute (`name` in lowercase) in the text of a tag.
    static func attribute(_ name: String, in tag: String) -> String? {
        var rest = tag[...]
        while let start = rest.firstIndex(where: isAttributeNameCharacter) {
            rest = rest[start...]
            let key = rest.prefix(while: isAttributeNameCharacter)
            rest = rest[key.endIndex...]
            let afterKey = rest.drop(while: \.isWhitespace)
            guard afterKey.first == "=" else {
                continue
            }
            var value = afterKey.dropFirst().drop(while: \.isWhitespace)
            let end: Substring.Index
            if let quote = value.first, quote == "\"" || quote == "'" {
                value = value.dropFirst()
                guard let close = value.firstIndex(of: quote) else {
                    continue
                }
                value = value[..<close]
                end = tag.index(after: close)
            } else {
                value = value.prefix { !$0.isWhitespace && !"\"'>".contains($0) }
                guard !value.isEmpty else {
                    continue
                }
                end = value.endIndex
            }
            if key.lowercased() == name {
                return String(value)
            }
            rest = tag[end...]
        }
        return nil
    }

    private static func isAttributeNameCharacter(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || character.isNumber || "_:-".contains(character))
    }

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": "\u{00A0}",
        "hellip": "…", "mdash": "—", "ndash": "–", "rsquo": "’", "lsquo": "‘", "rdquo": "”", "ldquo": "“",
    ]

    private static func decode(entity: String) -> String? {
        if entity.hasPrefix("#x") || entity.hasPrefix("#X") {
            return UInt32(entity.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
        }
        if entity.hasPrefix("#") {
            return UInt32(entity.dropFirst()).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
        }
        return namedEntities[entity]
    }

    private struct Parser {
        var blocks: [ReaderBlock] = []
        var runs: [TextRun] = []
        var italic = false
        var bold = false
        var inlineCode = false
        var link: String?
        var inPre = false
        var preText = ""

        mutating func parse(_ html: String) {
            var index = html.startIndex
            while index < html.endIndex {
                if html[index] == "<", let close = html[index...].firstIndex(of: ">") {
                    handleTag(String(html[html.index(after: index)..<close]))
                    index = html.index(after: close)
                } else {
                    let next = html[index...].dropFirst().firstIndex(of: "<") ?? html.endIndex
                    handleText(String(html[index..<next]))
                    index = next
                }
            }
            flushParagraph()
            if inPre {
                flushPre()
            }
        }

        mutating func handleTag(_ raw: String) {
            let tag = raw.trimmingCharacters(in: .whitespaces)
            let isClosing = tag.hasPrefix("/")
            let body = isClosing ? String(tag.dropFirst()) : tag
            let name = body.prefix { !$0.isWhitespace && $0 != "/" }.lowercased()
            switch name {
            case "p":
                if !inPre {
                    flushParagraph()
                }
            case "i", "em":
                italic = !isClosing
            case "b", "strong":
                bold = !isClosing
            case "a":
                link = isClosing ? nil : HNHTML.attribute("href", in: body).map(HNHTML.decodeEntities)
            case "pre":
                if isClosing {
                    flushPre()
                } else {
                    flushParagraph()
                    inPre = true
                    preText = ""
                }
            case "code":
                if !inPre {
                    inlineCode = !isClosing
                }
            case "br":
                if inPre {
                    preText += "\n"
                } else {
                    runs.append(TextRun(text: "\n"))
                }
            default:
                break
            }
        }

        mutating func handleText(_ raw: String) {
            let text = HNHTML.decodeEntities(raw)
            if inPre {
                preText += text
                return
            }
            let collapsed = HNHTML.collapsingWhitespace(text)
            runs.append(TextRun(text: collapsed, bold: bold, italic: italic, code: inlineCode, link: link))
        }

        mutating func flushParagraph() {
            var merged = ReaderBlock.merged(runs)
            runs = []
            trimEdges(&merged)
            guard !merged.isEmpty else {
                return
            }
            var kind = ReaderBlock.Kind.paragraph
            if merged[0].text.hasPrefix(">") {
                kind = .quote
                merged[0].text = String(merged[0].text.drop { $0 == ">" || $0 == " " })
                trimEdges(&merged)
            }
            if !merged.isEmpty {
                blocks.append(ReaderBlock(kind: kind, runs: merged))
            }
        }

        mutating func flushPre() {
            inPre = false
            let code = preText.trimmingCharacters(in: .newlines)
            preText = ""
            if !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                blocks.append(ReaderBlock(kind: .code, runs: [TextRun(text: code, code: true)]))
            }
        }

        func trimEdges(_ runs: inout [TextRun]) {
            while let first = runs.first, first.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                runs.removeFirst()
            }
            while let last = runs.last, last.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                runs.removeLast()
            }
            if !runs.isEmpty {
                runs[0].text = String(runs[0].text.drop { $0.isWhitespace })
                let lastIndex = runs.count - 1
                runs[lastIndex].text = String(runs[lastIndex].text.reversed().drop { $0.isWhitespace }.reversed())
            }
        }
    }
}
