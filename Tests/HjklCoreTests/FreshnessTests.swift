import Foundation
import Testing
@testable import HjklCore

private func story(_ id: Int, text: String? = nil) -> Story {
    Story(id: id, kind: .story, title: "Story \(id)", url: URL(string: "https://e.com/\(id)"), date: Date(timeIntervalSince1970: 0), textHTML: text, rankedCommentIDs: text == nil ? [] : [1, 2, 3])
}

private func date(_ seconds: TimeInterval) -> Date {
    Date(timeIntervalSince1970: seconds)
}

@Suite struct FeedFreshnessTests {
    @Test func aQueueFromAFreshRankingLeavesOutStoriesOnScreen() {
        let queue = FeedQueue(ids: [9, 1, 8, 2, 7, 3], seen: [1, 2, 8], hideSeen: true, shown: [1, 2, 3])
        #expect(queue.remaining == [9, 7])
        // 1 and 2 are seen but on screen: they are not "hidden", only 8 is.
        #expect(queue.hiddenSeenCount == 1)
    }

    @Test func aRankingIsStaleAfterHalfAnHour() {
        let fetched = date(1_000)
        #expect(!FeedFreshness.isStale(fetchedAt: fetched, now: fetched.addingTimeInterval(29 * 60)))
        #expect(FeedFreshness.isStale(fetchedAt: fetched, now: fetched.addingTimeInterval(30 * 60)))
    }

    @Test func countsNewStoriesAtTheTopOfTheRanking() {
        let ranking = [10, 11, 12, 13, 14, 15]
        #expect(FeedFreshness.newStoryCount(in: ranking, first: 4, seen: [10], shown: [11]) == 2)
        #expect(FeedFreshness.newStoryCount(in: ranking, first: 4, seen: [10, 12], shown: [11, 13]) == 0)
        #expect(FeedFreshness.newStoryCount(in: [], first: 30, seen: [], shown: []) == 0)
    }

    @Test func replacesOnlyTheStoriesAfterTheCurrentOne() {
        let stories = (1...5).map { story($0) }
        let result = FeedFreshness.replacingUpcoming(in: stories, after: 1, with: [story(2), story(9), story(8), story(9), story(7), story(6)])
        #expect(result.map(\.id) == [1, 2, 9, 8, 7])
    }

    @Test func aShortFreshBatchShortensTheList() {
        let stories = (1...5).map { story($0) }
        #expect(FeedFreshness.replacingUpcoming(in: stories, after: 2, with: [story(9)]).map(\.id) == [1, 2, 3, 9])
        #expect(FeedFreshness.replacingUpcoming(in: stories, after: 4, with: [story(9)]).map(\.id) == [1, 2, 3, 4, 5])
        #expect(FeedFreshness.replacingUpcoming(in: stories, after: 7, with: [story(9)]).map(\.id) == [1, 2, 3, 4, 5])
    }
}
