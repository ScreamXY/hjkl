import Foundation

/// Keeps a feed that stays open for a long time close to the ranking of now, without moving
/// the story on screen. hjkl never refreshes on its own while the reader reads; it only
/// replaces the stories the reader has not reached yet, and it answers "is there anything new?"
/// on the "all caught up" page instead of with a badge.
public enum FeedFreshness {
    /// A ranking older than this is fetched again when the reader comes back to the app or to
    /// the feed.
    public static let maximumAge: TimeInterval = 30 * 60
    /// A ranking younger than this is used again instead of fetched ("anything new?" on the
    /// "all caught up" page, then "load more").
    public static let reuseAge: TimeInterval = 60

    public static func isStale(fetchedAt: Date, maximumAge: TimeInterval = maximumAge, now: Date = .now) -> Bool {
        now.timeIntervalSince(fetchedAt) >= maximumAge
    }

    /// How many of the first `count` ids of a ranking the reader has neither seen nor got on
    /// screen.
    public static func newStoryCount(in ranking: [Int], first count: Int, seen: Set<Int>, shown: Set<Int>) -> Int {
        Set(ranking.prefix(count)).count { !seen.contains($0) && !shown.contains($0) }
    }

    /// The stories up to and including `index` stay where they are; the ones after it make room
    /// for `fresh`, which came from the front of `queue`. Fresh stories that are already among
    /// the kept ones are left out, and the list does not get longer than it was, so a batch stays
    /// a batch. Fresh stories that do not fit (the reader moved on while they loaded) go back to
    /// the front of the queue.
    public static func replacingUpcoming(in stories: [Story], after index: Int, with fresh: [Story], queue: FeedQueue) -> (stories: [Story], queue: FeedQueue) {
        var queue = queue
        guard stories.indices.contains(index) else {
            queue.putBack(fresh.map(\.id))
            return (stories, queue)
        }
        let kept = stories[...index]
        let keptIDs = Set(kept.map(\.id))
        var added = Set<Int>()
        let upcoming = fresh.filter { !keptIDs.contains($0.id) && added.insert($0.id).inserted }
        let room = stories.count - kept.count
        queue.putBack(upcoming.dropFirst(room).map(\.id))
        return (Array(kept) + upcoming.prefix(room), queue)
    }
}
