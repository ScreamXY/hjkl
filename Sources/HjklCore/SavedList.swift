import Foundation

/// A story the reader saved, with a copy of it from the moment it was saved, so the Saved feed
/// works even when the story cannot be loaded again.
public struct SavedStory: Identifiable, Hashable, Codable, Sendable {
    public var story: Story
    public var savedAt: Date

    public var id: Int { story.id }

    public init(story: Story, savedAt: Date) {
        self.story = story
        self.savedAt = savedAt
    }
}

/// A story the reader unsaved. Kept for a while, so a merge with another device's copy of the
/// list does not bring the story back.
public struct SavedRemoval: Hashable, Codable, Sendable {
    public var id: Int
    public var removedAt: Date

    public init(id: Int, removedAt: Date) {
        self.id = id
        self.removedAt = removedAt
    }
}

/// The saved stories, newest first.
///
/// The list is merged with the copies of the reader's other devices (iCloud): a story is saved
/// when any device saved it after the last time any device removed it.
public struct SavedList: Hashable, Codable, Sendable {
    /// How many removals are remembered for merges, newest first.
    public static let removalCapacity = 1_000

    public private(set) var items: [SavedStory]
    public private(set) var removals: [SavedRemoval]

    public init(items: [SavedStory] = [], removals: [SavedRemoval] = []) {
        self.items = items.sorted { ($0.savedAt, $0.id) > ($1.savedAt, $1.id) }
        self.removals = Array(removals.sorted { ($0.removedAt, $0.id) > ($1.removedAt, $1.id) }.prefix(Self.removalCapacity))
    }

    private enum CodingKeys: String, CodingKey {
        case items
        case removals
    }

    /// Older versions wrote no removals.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            items: try container.decode([SavedStory].self, forKey: .items),
            removals: try container.decodeIfPresent([SavedRemoval].self, forKey: .removals) ?? []
        )
    }

    public var stories: [Story] { items.map(\.story) }

    public func contains(_ id: Int) -> Bool {
        items.contains { $0.id == id }
    }

    /// Saves or unsaves the story. Returns true when it is saved afterwards.
    @discardableResult
    public mutating func toggle(_ story: Story, at date: Date = .now) -> Bool {
        if contains(story.id) {
            remove(story.id, at: date)
            return false
        }
        items.insert(SavedStory(story: story, savedAt: date), at: 0)
        return true
    }

    public mutating func remove(_ id: Int, at date: Date = .now) {
        items.removeAll { $0.id == id }
        removals.removeAll { $0.id == id }
        removals.insert(SavedRemoval(id: id, removedAt: date), at: 0)
        if removals.count > Self.removalCapacity {
            removals.removeLast(removals.count - Self.removalCapacity)
        }
    }

    /// Updates the copies with fresh data (points, comments), keeping order and save dates.
    public mutating func refresh(with fresh: [Story]) {
        let byID = Dictionary(fresh.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for index in items.indices {
            if let story = byID[items[index].id] {
                items[index].story = story
            }
        }
    }

    /// This list combined with the copy of another device. Of two saves of the same story the
    /// later one counts; this list's copy wins a tie, because a synced copy may be compacted.
    /// A removal takes out the saves up to its date; a later save brings the story back.
    public func merged(with other: SavedList) -> SavedList {
        var removedAt: [Int: Date] = [:]
        for removal in removals + other.removals {
            removedAt[removal.id] = max(removedAt[removal.id] ?? .distantPast, removal.removedAt)
        }
        var saved: [Int: SavedStory] = [:]
        for item in items {
            saved[item.id] = item
        }
        for item in other.items where item.savedAt > (saved[item.id]?.savedAt ?? .distantPast) {
            saved[item.id] = item
        }
        let kept = saved.values.filter { item in
            removedAt[item.id].map { item.savedAt > $0 } ?? true
        }
        let keptIDs = Set(kept.map(\.id))
        let merged = SavedList(
            items: kept,
            removals: removedAt.filter { !keptIDs.contains($0.key) }.map { SavedRemoval(id: $0.key, removedAt: $0.value) }
        )
        return merged == self ? self : merged
    }

    /// A copy for iCloud: without the Ask HN text and comment ids (the app loads them again),
    /// and without the oldest saves when the encoded list would be larger than `byteLimit`.
    /// Leaving out a save does not remove it on other devices; only removals do that.
    public func compacted(byteLimit: Int) -> SavedList {
        var copy = SavedList(
            items: items.map { item in
                var item = item
                item.story.textHTML = nil
                item.story.rankedCommentIDs = []
                return item
            },
            removals: removals
        )
        let encoder = JSONEncoder()
        while let data = try? encoder.encode(copy), data.count > byteLimit, !(copy.items.isEmpty && copy.removals.isEmpty) {
            if copy.items.isEmpty {
                copy.removals.removeLast(max(copy.removals.count / 10, 1))
            } else {
                copy.items.removeLast(max(copy.items.count / 10, 1))
            }
        }
        return copy
    }
}
