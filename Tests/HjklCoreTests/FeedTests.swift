import Foundation
import Testing
@testable import HjklCore

@Suite struct FeedQueueTests {
    @Test func servesFiniteBatchesInOrder() {
        var queue = FeedQueue(ids: Array(1...70))
        #expect(queue.next(30) == Array(1...30))
        #expect(queue.next(30) == Array(31...60))
        #expect(queue.next(30) == Array(61...70))
        #expect(queue.isEmpty)
        #expect(queue.next(30).isEmpty)
    }

    @Test func skipsSeenAndDuplicates() {
        let queue = FeedQueue(ids: [5, 4, 5, 3, 2, 1], seen: [4, 2], hideSeen: true)
        #expect(queue.remaining == [5, 3, 1])
        #expect(queue.hiddenSeenCount == 2)
        let showAll = FeedQueue(ids: [5, 4, 3], seen: [4], hideSeen: false)
        #expect(showAll.remaining == [5, 4, 3])
        #expect(showAll.hiddenSeenCount == 0)
    }

    @Test func failedIdsComeFirstInTheNextBatch() {
        var queue = FeedQueue(ids: Array(1...40))
        #expect(queue.next(30) == Array(1...30))
        // 2 and 3 failed to load.
        queue.putBack([2, 3])
        #expect(queue.next(30) == [2, 3] + Array(31...40))
        #expect(queue.isEmpty)
    }

    @Test func seenListIsCappedAndCodable() throws {
        var list = SeenList()
        for id in 0..<(SeenList.capacity + 10) {
            list.insert(id)
        }
        list.insert(SeenList.capacity + 5)
        #expect(list.ids.count == SeenList.capacity)
        #expect(!list.contains(0))
        #expect(list.contains(SeenList.capacity + 9))
        let decoded = try JSONDecoder().decode(SeenList.self, from: JSONEncoder().encode(list))
        #expect(decoded == list)
        #expect(decoded.contains(SeenList.capacity + 9))
    }

    @Test func feedsMapToSources() {
        #expect(Feed.top.firebaseList == "topstories")
        #expect(Feed.past.firebaseList == nil)
        #expect(Feed.comments.firebaseList == nil)
        #expect(Feed.top.hidesSeenStories)
        #expect(!Feed.past.hidesSeenStories)
    }
}

@Suite struct StoryPageTests {
    let loading: [StoryPage] = [.cover, .summary, .readerStatus, .discussion]
    let loaded: [StoryPage] = [.cover, .summary, .reader(0), .reader(1), .reader(2), .discussion]

    @Test func pagesKeepTheirPlaceWhenTheArticleArrives() {
        #expect(StoryPage.discussion.index(in: loaded) == 5)
        #expect(StoryPage.summary.index(in: loaded) == 1)
        #expect(StoryPage.cover.index(in: loaded) == 0)
    }

    @Test func statusPageAndFirstArticlePageStandForEachOther() {
        #expect(StoryPage.readerStatus.index(in: loaded) == 2)
        #expect(StoryPage.reader(0).index(in: loading) == 2)
        #expect(StoryPage.reader(2).index(in: loading) == 2)
    }

    @Test func aMissingArticlePageBecomesTheLastOne() {
        #expect(StoryPage.reader(7).index(in: loaded) == 4)
    }

    @Test func aPageThatIsGoneHasNoPlace() {
        #expect(StoryPage.summary.index(in: [.cover, .reader(0), .discussion]) == nil)
        #expect(StoryPage.reader(1).index(in: [.cover, .discussion]) == nil)
        #expect(StoryPage.discussion.index(in: [.cover]) == nil)
    }
}

@Suite struct ReaderPaginatorTests {
    /// Fake metrics: every 10 characters are one 20 pt line.
    static func measure(_ block: ReaderBlock) -> Double {
        let lines = max(1, (block.plainText.count + 9) / 10)
        return Double(lines) * 20
    }

    func paragraph(_ words: Int, prefix: String = "w") -> ReaderBlock {
        ReaderBlock(kind: .paragraph, runs: [TextRun(text: (0..<words).map { "\(prefix)\($0 % 10)" }.joined(separator: " "))])
    }

    @Test func packsSmallBlocksOnOnePage() {
        let paginator = ReaderPaginator(pageHeight: 200, blockSpacing: 10, measure: Self.measure)
        let pages = paginator.pages(for: [paragraph(3), paragraph(3), paragraph(3)])
        #expect(pages.count == 1)
    }

    /// Measuring text is the slow part of paging, and it runs on the main thread.
    @Test func measuresABlockThatFitsOnce() {
        var calls = 0
        let paginator = ReaderPaginator(pageHeight: 200, blockSpacing: 10) { block in
            calls += 1
            return Self.measure(block)
        }
        _ = paginator.pages(for: [paragraph(3), paragraph(3), paragraph(3)])
        #expect(calls == 3)
    }

    @Test func splitsLongParagraphsWithoutLosingText() throws {
        let paginator = ReaderPaginator(pageHeight: 100, blockSpacing: 10, measure: Self.measure)
        let long = paragraph(60)
        let pages = paginator.pages(for: [long])
        #expect(pages.count > 1)
        var text = ""
        for page in pages {
            guard case .text(let blocks) = page else {
                Issue.record("expected text page")
                return
            }
            for block in blocks {
                #expect(Self.measure(block) <= 100)
                text += (text.isEmpty ? "" : " ") + block.plainText
            }
        }
        #expect(text == long.plainText)
    }

    @Test func givesImagesTheirOwnPagesAndCapsThem() {
        let image = ReaderBlock(kind: .image, src: "https://e.com/a.png")
        let paginator = ReaderPaginator(pageHeight: 200, maxImagePages: 2, measure: Self.measure)
        let pages = paginator.pages(for: [paragraph(2), image, image, image, paragraph(2)])
        #expect(pages.count == 4)
        #expect(pages[1] == .image(image))
        #expect(pages[2] == .image(image))
    }

    @Test func neverEndsAPageWithAHeading() {
        let heading = ReaderBlock(kind: .heading, level: 2, runs: [TextRun(text: "Heading")])
        let paginator = ReaderPaginator(pageHeight: 100, blockSpacing: 0, measure: Self.measure)
        // 60 pt of text + 20 pt heading fit, the next paragraph (40 pt) does not.
        let pages = paginator.pages(for: [paragraph(9), heading, ReaderBlock(kind: .heading, level: 3, runs: [TextRun(text: "A long sub heading text")])])
        guard case .text(let first) = pages.first else {
            Issue.record("expected text page")
            return
        }
        #expect(first.last?.kind != .heading)
        guard case .text(let second) = pages.dropFirst().first else {
            Issue.record("expected second text page")
            return
        }
        #expect(second.first == heading)
    }

    @Test func splitsCodeByLines() {
        let code = ReaderBlock(kind: .code, runs: [TextRun(text: "line one\nline two\nline three\nline four", code: true)])
        let tokens = ReaderPaginator.tokens(of: code)
        #expect(tokens.count == 4)
        #expect(tokens[0].text == "line one\n")
    }
}
