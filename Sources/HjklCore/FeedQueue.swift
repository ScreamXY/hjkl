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

/// Story ids the reader has looked at, oldest first, each with the time it was seen, capped so
/// it stays small.
///
/// The list is merged with the copies of the reader's other devices (iCloud). A merge is the
/// union of both lists. "Forget seen stories" sets `resetAt`; a merge leaves out the ids a list
/// saw before the other list's reset, so a forgotten list does not come back from another device,
/// and the stories another device saw after the reset stay seen.
public struct SeenList: Codable, Hashable, Sendable {
    public static let capacity = 5_000

    public private(set) var ids: [Int]
    /// When each of `ids` was seen, in whole seconds since 1970 (small in the iCloud copy).
    private var seenAt: [Int]
    /// When the reader last forgot the seen stories, on any device. Nil when never.
    public private(set) var resetAt: Date?
    private var lookup: Set<Int>

    /// Ids without a time (older versions stored none) count as seen at the reset, or before any
    /// reset when there was none.
    public init(ids: [Int] = [], resetAt: Date? = nil) {
        let time = resetAt.map(Self.seconds) ?? 0
        self.init(entries: ids.map { ($0, time) }, resetAt: resetAt)
    }

    private init(entries: [(id: Int, time: Int)], resetAt: Date?) {
        var unique = Set<Int>()
        let kept = entries.filter { unique.insert($0.id).inserted }.suffix(Self.capacity)
        ids = kept.map(\.id)
        seenAt = kept.map(\.time)
        self.resetAt = resetAt
        lookup = Set(ids)
    }

    private enum CodingKeys: String, CodingKey {
        case ids
        case seenAt
        case resetAt
    }

    /// Reads the current format, the one without times, and the plain array of ids that older
    /// versions wrote.
    public init(from decoder: any Decoder) throws {
        if let ids = try? decoder.singleValueContainer().decode([Int].self) {
            self.init(ids: ids)
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let ids = try container.decode([Int].self, forKey: .ids)
        let resetAt = try container.decodeIfPresent(Date.self, forKey: .resetAt)
        guard let seenAt = try container.decodeIfPresent([Int].self, forKey: .seenAt), seenAt.count == ids.count else {
            self.init(ids: ids, resetAt: resetAt)
            return
        }
        self.init(entries: zip(ids, seenAt).map { ($0, $1) }, resetAt: resetAt)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ids, forKey: .ids)
        try container.encode(seenAt, forKey: .seenAt)
        try container.encodeIfPresent(resetAt, forKey: .resetAt)
    }

    public var all: Set<Int> { lookup }

    public func contains(_ id: Int) -> Bool {
        lookup.contains(id)
    }

    public mutating func insert(_ id: Int, at date: Date = .now) {
        guard lookup.insert(id).inserted else {
            return
        }
        ids.append(id)
        seenAt.append(Self.seconds(date))
        if ids.count > Self.capacity {
            lookup.remove(ids.removeFirst())
            seenAt.removeFirst()
        }
    }

    /// An empty list that takes out everything seen before `date` when it is merged.
    public static func forgotten(at date: Date) -> SeenList {
        SeenList(resetAt: date)
    }

    /// This list combined with the copy of another device: the ids of both, except the ones a
    /// list saw before the other list's reset. An id seen on both counts with its later time.
    /// When the union is over capacity, the ids seen last stay; of ids with the same time, the
    /// highest, because Hacker News ids grow over time.
    public func merged(with other: SeenList) -> SeenList {
        let mine = times(since: other.resetAt)
        let union = mine.merging(other.times(since: resetAt), uniquingKeysWith: max)
        let reset = [resetAt, other.resetAt].compactMap { $0 }.max()
        if reset == resetAt, mine.count == ids.count, union == mine {
            return self
        }
        let entries = union.map { (id: $0.key, time: $0.value) }.sorted { ($0.time, $0.id) < ($1.time, $1.id) }
        return SeenList(entries: entries, resetAt: reset)
    }

    /// The ids seen at or after `date` (all of them when it is nil), with their times.
    private func times(since date: Date?) -> [Int: Int] {
        let cutoff = date.map(Self.seconds) ?? .min
        return Dictionary(zip(ids, seenAt).filter { $0.1 >= cutoff }, uniquingKeysWith: max)
    }

    private static func seconds(_ date: Date) -> Int {
        Int(date.timeIntervalSince1970.rounded(.down))
    }
}
