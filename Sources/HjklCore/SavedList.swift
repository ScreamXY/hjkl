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

/// The saved stories, newest first.
public struct SavedList: Hashable, Codable, Sendable {
    public private(set) var items: [SavedStory]

    public init(items: [SavedStory] = []) {
        self.items = items.sorted { $0.savedAt > $1.savedAt }
    }

    public var stories: [Story] { items.map(\.story) }

    public func contains(_ id: Int) -> Bool {
        items.contains { $0.id == id }
    }

    /// Saves or unsaves the story. Returns true when it is saved afterwards.
    @discardableResult
    public mutating func toggle(_ story: Story, at date: Date = .now) -> Bool {
        if contains(story.id) {
            remove(story.id)
            return false
        }
        items.insert(SavedStory(story: story, savedAt: date), at: 0)
        return true
    }

    public mutating func remove(_ id: Int) {
        items.removeAll { $0.id == id }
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
}
