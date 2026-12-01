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
public struct SeenList: Codable, Hashable, Sendable {
    public static let capacity = 5_000

    public private(set) var ids: [Int]
    private var lookup: Set<Int>

    public init(ids: [Int] = []) {
        self.ids = Array(ids.suffix(Self.capacity))
        lookup = Set(self.ids)
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        self.init(ids: try container.decode([Int].self))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(ids)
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
}
