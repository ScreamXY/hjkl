import Foundation

/// The ids of a feed that are not on screen yet. hjkl shows a feed in finite batches
/// (30 by default); after each batch the reader decides whether to load more.
public struct FeedQueue: Hashable, Sendable {
    public private(set) var remaining: [Int]
    /// How many ids were skipped because they were seen before.
    public private(set) var hiddenSeenCount: Int

    /// `shown` are ids that are already on screen. They are left out and do not count as
    /// hidden, so a queue made from a fresh ranking brings only stories that are new to the list.
    public init(ids: [Int], seen: Set<Int> = [], hideSeen: Bool = false, shown: Set<Int> = []) {
        var unique = Set<Int>()
        var ordered: [Int] = []
        var hidden = 0
        for id in ids where unique.insert(id).inserted && !shown.contains(id) {
            if hideSeen && seen.contains(id) {
                hidden += 1
            } else {
                ordered.append(id)
            }
        }
        remaining = ordered
        hiddenSeenCount = hidden
    }

    public var isEmpty: Bool { remaining.isEmpty }

    public mutating func next(_ count: Int) -> [Int] {
        let batch = Array(remaining.prefix(count))
        remaining.removeFirst(batch.count)
        return batch
    }

    /// Puts ids back at the front, in their order: the ones whose request failed, so the next
    /// batch tries them again and no story is lost.
    public mutating func putBack(_ ids: [Int]) {
        remaining.insert(contentsOf: ids, at: 0)
    }
}

/// Story ids the reader has looked at, oldest first, capped so it stays small.
///
/// The list is merged with the copies of the reader's other devices (iCloud). A merge is the
/// union of both lists. "Forget seen stories" sets `resetAt`; the list with the later reset wins
/// a merge, so a forgotten list does not come back from another device.
public struct SeenList: Codable, Hashable, Sendable {
    public static let capacity = 5_000

    public private(set) var ids: [Int]
    /// When the reader last forgot the seen stories, on any device. Nil when never.
    public private(set) var resetAt: Date?
    private var lookup: Set<Int>

    public init(ids: [Int] = [], resetAt: Date? = nil) {
        self.ids = Array(ids.suffix(Self.capacity))
        self.resetAt = resetAt
        lookup = Set(self.ids)
    }

    private enum CodingKeys: String, CodingKey {
        case ids
        case resetAt
    }

    /// Reads both the current format and the plain array of ids that older versions wrote.
    public init(from decoder: any Decoder) throws {
        if let ids = try? decoder.singleValueContainer().decode([Int].self) {
            self.init(ids: ids)
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            ids: try container.decode([Int].self, forKey: .ids),
            resetAt: try container.decodeIfPresent(Date.self, forKey: .resetAt)
        )
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ids, forKey: .ids)
        try container.encodeIfPresent(resetAt, forKey: .resetAt)
    }

    public var all: Set<Int> { lookup }

    public func contains(_ id: Int) -> Bool {
        lookup.contains(id)
    }

    public mutating func insert(_ id: Int) {
        guard lookup.insert(id).inserted else {
            return
        }
        ids.append(id)
        if ids.count > Self.capacity {
            lookup.remove(ids.removeFirst())
        }
    }

    /// An empty list that wins merges against everything seen before `date`.
    public static func forgotten(at date: Date) -> SeenList {
        SeenList(resetAt: date)
    }

    /// This list combined with the copy of another device. The list that was forgotten later
    /// wins; otherwise the result has the ids of both. When the union is over capacity, the
    /// highest ids stay: Hacker News ids grow over time, so those are the newest stories.
    public func merged(with other: SeenList) -> SeenList {
        let mine = resetAt ?? .distantPast
        let theirs = other.resetAt ?? .distantPast
        if theirs > mine {
            return other
        }
        if mine > theirs || other.lookup.isSubset(of: lookup) {
            return self
        }
        return SeenList(ids: lookup.union(other.lookup).sorted(), resetAt: resetAt)
    }
}
