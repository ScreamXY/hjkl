import Foundation

/// Keeps a feed that stays open for a long time close to the ranking of now, without moving
/// the story on screen. hjkl never refreshes on its own while the reader reads; it only
/// replaces the stories the reader has not reached yet, and it answers "is there anything new?"
/// on the "all caught up" page instead of with a badge.
public enum FeedFreshness {
    /// A ranking older than this is fetched again when the reader comes back to the app or to
    /// the feed.
    public static let maximumAge: TimeInterval = 30 * 60

    public static func isStale(fetchedAt: Date, now: Date = .now) -> Bool {
        now.timeIntervalSince(fetchedAt) >= maximumAge
    }

    /// How many of the first `count` ids of a ranking the reader has neither seen nor got on
    /// screen.
    public static func newStoryCount(in ranking: [Int], first count: Int, seen: Set<Int>, shown: Set<Int>) -> Int {
        Set(ranking.prefix(count)).count { !seen.contains($0) && !shown.contains($0) }
    }

    /// The stories up to and including `index` stay where they are; the ones after it make room
    /// for `fresh`. Fresh stories that are already among the kept ones are left out, and the
    /// list does not get longer than it was, so a batch stays a batch.
    public static func replacingUpcoming(in stories: [Story], after index: Int, with fresh: [Story]) -> [Story] {
        guard stories.indices.contains(index) else {
            return stories
        }
        let kept = stories[...index]
        let keptIDs = Set(kept.map(\.id))
        var added = Set<Int>()
        let upcoming = fresh.filter { !keptIDs.contains($0.id) && added.insert($0.id).inserted }
        return Array(kept) + upcoming.prefix(stories.count - kept.count)
    }
}
