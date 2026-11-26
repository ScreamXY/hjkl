import Foundation
import Testing
@testable import HjklCore

@Suite struct SavedListTests {
    func story(_ id: Int, points: Int = 1) -> Story {
        Story(id: id, kind: .story, title: "Story \(id)", url: URL(string: "https://e.com/\(id)"), points: points, date: Date(timeIntervalSince1970: 0))
    }

    @Test func togglesNewestFirst() {
        var list = SavedList()
        let savedFirst = list.toggle(story(1), at: Date(timeIntervalSince1970: 10))
        let savedSecond = list.toggle(story(2), at: Date(timeIntervalSince1970: 20))
        #expect(savedFirst && savedSecond)
        #expect(list.stories.map(\.id) == [2, 1])
        let savedAgain = list.toggle(story(1))
        #expect(!savedAgain)
        #expect(list.stories.map(\.id) == [2])
        #expect(!list.contains(1))
    }

    @Test func refreshKeepsOrderAndDates() throws {
        var list = SavedList()
        list.toggle(story(1), at: Date(timeIntervalSince1970: 10))
        list.toggle(story(2), at: Date(timeIntervalSince1970: 20))
        list.refresh(with: [story(1, points: 99), story(3)])
        #expect(list.stories.map(\.id) == [2, 1])
        #expect(list.items[1].story.points == 99)
        #expect(list.items[1].savedAt == Date(timeIntervalSince1970: 10))
    }

    @Test func roundTripsThroughJSON() throws {
        var list = SavedList()
        list.toggle(story(7), at: Date(timeIntervalSince1970: 5))
        let decoded = try JSONDecoder().decode(SavedList.self, from: JSONEncoder().encode(list))
        #expect(decoded == list)
    }
}

@Suite struct CommentThreadTests {
    let comments = CommentTree.build(from: AlgoliaItem(id: 1, type: "story", author: "op", text: nil, children: [
        AlgoliaItem(id: 10, author: "a", text: "Top <i>one</i>", children: [
            AlgoliaItem(id: 11, author: "b", text: "Reply to a", children: [
                AlgoliaItem(id: 12, author: "c", text: "Deep reply"),
            ]),
            AlgoliaItem(id: 13, author: "d", text: "Second reply"),
        ]),
        AlgoliaItem(id: 20, author: "e", text: "Top two"),
    ]))

    @Test func flattensThreadsDepthFirstWithParentContext() throws {
        let threads = CommentTree.threads(for: comments)
        #expect(threads.map(\.id) == [10, 20])
        let first = threads[0]
        #expect(first.entries.map(\.id) == [10, 11, 12, 13])
        #expect(first.entries.map(\.depth) == [0, 1, 2, 1])
        #expect(first.root.replyCount == 3)
        #expect(first.entries[1].parentAuthor == "a")
        #expect(first.entries[1].parentExcerpt == "Top one")
        #expect(first.entries[2].parentAuthor == "b")
        #expect(first.root.parentAuthor == nil)
    }

    @Test func pagesSplitLongCommentsIntoParts() {
        let long = String(repeating: "word ", count: 60)
        let thread = CommentTree.threads(for: [Comment(id: 5, author: "x", textHTML: long, date: nil, replies: [
            Comment(id: 6, author: "y", textHTML: "short", date: nil, replies: []),
        ])])[0]
        // Fake metrics: every 10 characters are one 20 pt line, 100 pt per page.
        let paginator = ReaderPaginator(pageHeight: 100, blockSpacing: 0) { block in
            Double(max(1, (block.plainText.count + 9) / 10)) * 20
        }
        let pages = thread.pages(using: paginator)
        let firstParts = pages.filter { $0.entry.id == 5 }
        #expect(firstParts.count > 1)
        #expect(firstParts.map(\.part) == Array(0..<firstParts.count))
        #expect(firstParts.allSatisfy { $0.partCount == firstParts.count })
        #expect(pages.last?.entry.id == 6)
        #expect(pages.last?.partCount == 1)
    }

    @Test func removedCommentsKeepOnePage() {
        let thread = CommentTree.threads(for: [Comment(id: 5, author: nil, textHTML: nil, date: nil, replies: [
            Comment(id: 6, author: "y", textHTML: "still here", date: nil, replies: []),
        ])])[0]
        let pages = thread.pages(using: ReaderPaginator(pageHeight: 100) { _ in 20 })
        #expect(pages.count == 2)
        #expect(pages[0].entry.isRemoved)
        #expect(pages[0].blocks.isEmpty)
    }
}
