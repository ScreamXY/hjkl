import Foundation
import Testing
@testable import HjklCore

@Suite struct HNHTMLTests {
    @Test func decodesEntities() {
        #expect(HNHTML.decodeEntities("I&#x27;ll &amp; you&#39;re &lt;3 https:&#x2F;&#x2F;a.b &quot;q&quot;") == "I'll & you're <3 https://a.b \"q\"")
        #expect(HNHTML.decodeEntities("AT&T &unknown; &") == "AT&T &unknown; &")
    }

    @Test func splitsParagraphsAndKeepsInlineStyles() {
        let html = #"First line.<p>Second <i>very</i> nice, see <a href="https:&#x2F;&#x2F;example.com&#x2F;x" rel="nofollow">example</a>."#
        let blocks = HNHTML.blocks(from: html)
        #expect(blocks.count == 2)
        #expect(blocks[0].plainText == "First line.")
        #expect(blocks[1].plainText == "Second very nice, see example.")
        #expect(blocks[1].runs.contains { $0.italic && $0.text == "very" })
        #expect(blocks[1].runs.contains { $0.link == "https://example.com/x" && $0.text == "example" })
    }

    @Test func parsesCodeBlocksAndQuotes() {
        let html = "&gt; quoted text<p><pre><code>  let x = 1\n  print(x)\n</code></pre>After"
        let blocks = HNHTML.blocks(from: html)
        #expect(blocks.map(\.kind) == [.quote, .code, .paragraph])
        #expect(blocks[0].plainText == "quoted text")
        #expect(blocks[1].plainText == "  let x = 1\n  print(x)")
        #expect(blocks[2].plainText == "After")
    }

    @Test func collapsesWhitespace() {
        #expect(HNHTML.plainText(from: "a\n   b\t c") == "a b c")
        #expect(HNHTML.collapsingWhitespace(" a\r\n\u{A0}b ") == " a b ")
        #expect(HNHTML.collapsingWhitespace("").isEmpty)
    }

    @Test func readsAttributes() {
        #expect(HNHTML.attribute("href", in: #"a rel="nofollow" HREF = 'x y'"#) == "x y")
        #expect(HNHTML.attribute("href", in: "a href=x>") == "x")
        #expect(HNHTML.attribute("href", in: #"a title="href=no" href="yes""#) == "yes")
        #expect(HNHTML.attribute("href", in: #"a data-1="href=no" href="yes""#) == "yes")
        #expect(HNHTML.attribute("href", in: #"a href="""#) == "")
        #expect(HNHTML.attribute("href", in: #"a href="open"#) == nil)
        #expect(HNHTML.attribute("href", in: "a data-href=x href") == nil)
    }

    @Test func countsWithTheRightForm() {
        #expect([0, 1, 2].map { $0.counted("reply", "replies") } == ["0 replies", "1 reply", "2 replies"])
    }

    @Test func attributedTextCarriesLinks() {
        let block = ReaderBlock(kind: .paragraph, runs: [TextRun(text: "go "), TextRun(text: "here", link: "https://x.org")])
        let text = block.attributedText
        #expect(String(text.characters) == "go here")
        #expect(text.runs.contains { $0.link == URL(string: "https://x.org") })
    }
}

@Suite struct MetaImageTests {
    let base = URL(string: "https://example.com/blog/post")!

    @Test func prefersOpenGraphImage() {
        let html = """
            <html><head>
            <meta name="twitter:image" content="https://cdn.example.com/twitter.png">
            <meta content="/img/og.png" property="og:image" />
            </head><body><meta property="og:image" content="https://late.example.com/x.png"></body></html>
            """
        #expect(MetaImage.imageURL(inHTML: html, baseURL: base)?.absoluteString == "https://example.com/img/og.png")
    }

    @Test func fallsBackToTwitterAndImageSrc() {
        #expect(MetaImage.imageURL(inHTML: "<meta name='twitter:image' content='https://t.co/a.jpg'>", baseURL: base)?.absoluteString == "https://t.co/a.jpg")
        #expect(MetaImage.imageURL(inHTML: #"<link rel="image_src" href="pic.jpg">"#, baseURL: base)?.absoluteString == "https://example.com/blog/pic.jpg")
        #expect(MetaImage.imageURL(inHTML: "<head><title>x</title></head>", baseURL: base) == nil)
        #expect(MetaImage.imageURL(inHTML: #"<meta property="og:image" content="data:image/png;base64,AAA">"#, baseURL: base) == nil)
    }
}

@Suite struct ReaderDocumentTests {
    @Test func decodesExtractorJSON() throws {
        let json = #"""
            {"title":"T","siteName":"Site","leadImage":"https://e.com/a.png","blocks":[
              {"kind":"heading","level":2,"runs":[{"text":"Intro"}]},
              {"kind":"paragraph","runs":[{"text":"Hello "},{"text":"world","bold":true}]},
              {"kind":"image","src":"https://e.com/b.png","alt":"A picture"},
              {"kind":"image","src":"/relative.png"}
            ]}
            """#
        let document = try ReaderDocument.decode(json: json)
        #expect(document.blocks.count == 4)
        #expect(document.plainText == "Intro\n\nHello world")
        #expect(document.wordCount == 3)
        #expect(document.leadImageURL?.absoluteString == "https://e.com/a.png")
        #expect(document.blocks[2].imageURL != nil)
        #expect(document.blocks[3].imageURL == nil)
    }

    @Test func dropsLeadingTitleAndByline() {
        let document = ReaderDocument(title: "Big News", byline: "Emma Roth", blocks: [
            ReaderBlock(kind: .heading, runs: [TextRun(text: "Big News")]),
            ReaderBlock(kind: .paragraph, runs: [TextRun(text: "Emma Roth ")]),
            ReaderBlock(kind: .paragraph, runs: [TextRun(text: "The story starts.")]),
            ReaderBlock(kind: .paragraph, runs: [TextRun(text: "Emma Roth")]),
        ])
        #expect(document.bodyBlocks.map(\.plainText) == ["The story starts.", "Emma Roth"])
    }

    @Test func headerLineLeavesOutAnAuthorWhoIsTheSite() {
        let words = Array(repeating: "word", count: 460).joined(separator: " ")
        let body = [ReaderBlock(kind: .paragraph, runs: [TextRun(text: words)])]
        let blog = ReaderDocument(byline: "By Jan-Lukas Else", siteName: "Jan-Lukas Else", blocks: body)
        #expect(blog.headerLine(fallbackSiteName: "janlukas.blog") == "Jan-Lukas Else · 2 min read")
        let paper = ReaderDocument(byline: "Emma Roth", siteName: "The Verge", blocks: body)
        #expect(paper.headerLine(fallbackSiteName: "theverge.com") == "The Verge · Emma Roth · 2 min read")
        let bare = ReaderDocument(byline: "  ", siteName: "", blocks: [])
        #expect(bare.headerLine(fallbackSiteName: "example.com") == "example.com · 1 min read")
    }

    @Test func skipsSVGAndBadgeImages() {
        func image(_ src: String) -> ReaderBlock {
            ReaderBlock(kind: .image, src: src, alt: "x")
        }
        #expect(image("https://example.com/photo.jpg").imageURL != nil)
        #expect(image("https://example.com/diagram.SVG").imageURL == nil)
        #expect(image("https://img.shields.io/github/license/a/b").imageURL == nil)
        // GitHub README: camo proxy with the original URL in hex.
        let badge = Array("https://img.shields.io/badge/License-MIT-yellow.svg".utf8).map { String(format: "%02x", $0) }.joined()
        #expect(image("https://camo.githubusercontent.com/6cd0120cc4c5/\(badge)").imageURL == nil)
        let photo = Array("https://example.com/screenshot.png".utf8).map { String(format: "%02x", $0) }.joined()
        #expect(image("https://camo.githubusercontent.com/6cd0120cc4c5/\(photo)").imageURL != nil)
        #expect(image("https://camo.githubusercontent.com/6cd0120cc4c5/not-hex").imageURL != nil)
    }

    @Test func dropsALeadingByLine() {
        // Readability took "Emma Roth" from the page metadata and kept the visible "By" line.
        let document = ReaderDocument(title: "Big News", byline: "Emma Roth", blocks: [
            ReaderBlock(kind: .paragraph, runs: [TextRun(text: "By  Emma Roth")]),
            ReaderBlock(kind: .paragraph, runs: [TextRun(text: "by: EMMA ROTH.")]),
            ReaderBlock(kind: .paragraph, runs: [TextRun(text: "By Emma Roth and the team, who wrote this.")]),
        ])
        #expect(document.bodyBlocks.map(\.plainText) == ["By Emma Roth and the team, who wrote this."])

        let bylineWithBy = ReaderDocument(title: nil, byline: "By Emma Roth", blocks: [
            ReaderBlock(kind: .paragraph, runs: [TextRun(text: "Emma Roth")]),
            ReaderBlock(kind: .paragraph, runs: [TextRun(text: "Text.")]),
        ])
        #expect(bylineWithBy.bodyBlocks.map(\.plainText) == ["Text."])
    }
}

@Suite struct SummaryPromptTests {
    @Test func parsesBullets() {
        let response = """
            Here are the key points:
            - First point.
            • Second point
            2. Third point

            * Fourth
            • - Fifth, with a double marker
            – Sixth
            """
        #expect(SummaryPrompt.bullets(from: response) == ["First point.", "Second point", "Third point", "Fourth", "Fifth, with a double marker", "Sixth"])
    }

    @Test func clipsAtSentenceEnd() {
        let text = String(repeating: "Word word word. ", count: 100)
        let clipped = SummaryPrompt.clip(text, to: 50)
        #expect(clipped.count < 60)
        #expect(clipped.hasSuffix(". …"))
    }

    @Test func discussionStaysInBudget() {
        let comments = (0..<50).map { Comment(id: $0, author: "u\($0)", textHTML: String(repeating: "opinion ", count: 100), date: nil, replies: []) }
        let prompt = SummaryPrompt.discussion(title: "T", comments: comments, limit: 2_000)
        #expect(prompt.count < 2_400)
        #expect(prompt.contains("\"T\""))
    }
}
