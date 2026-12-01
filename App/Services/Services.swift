import Foundation
import Observation

/// Shared, app-wide services and caches. Everything runs on the main actor; network work is
/// awaited, so the UI never blocks.
@MainActor
final class Services {
    static let shared = Services()

    let client = HNClient()
    let summarizer = Summarizer()
    let seen = SeenStore()
    let saved = SavedStore()
    private(set) lazy var sync = CloudSync(seen: seen, saved: saved)
    private let extractor = ReaderExtractor()

    private let documents = TaskCache<URL, ReaderDocument?>()
    private let previews = TaskCache<URL, URL?>()
    private let commentTrees = TaskCache<Int, [Comment]>()

    /// The readable article, extracted once per URL. Nil when the page has no article; throws
    /// when the page did not load.
    func document(for url: URL) async throws -> ReaderDocument? {
        try await documents.value(for: url) {
            Task { try await self.extractor.extract(url) }
        }
    }

    /// The cover image of a page. Nil when the page names none; throws when the page could not
    /// be reached.
    func previewImage(for url: URL) async throws -> URL? {
        let client = client
        return try await previews.value(for: url) {
            Task.detached(priority: .utility) { try await client.previewImage(for: url) }
        }
    }

    /// The whole comment thread, with top-level comments in HN's ranked order.
    func comments(for story: Story) async throws -> [Comment] {
        let id = story.discussionID
        let client = client
        let knownRanking = story.storyID == nil ? story.rankedCommentIDs : []
        return try await commentTrees.value(for: id) {
            Task.detached(priority: .userInitiated) {
                async let tree = client.itemTree(id)
                async let ranking: [Int] = knownRanking.isEmpty ? ((try? await client.item(id))?.kids ?? []) : knownRanking
                return CommentTree.build(from: try await tree, rankedTopLevelIDs: await ranking)
            }
        }
    }
}

/// Work that runs once per key. Callers that come while it runs wait for the same task, and
/// later callers get its answer. A failure is forgotten, so the next caller tries again.
@MainActor
final class TaskCache<Key: Hashable, Value: Sendable> {
    private var tasks: [Key: Task<Value, any Error>] = [:]

    func value(for key: Key, start: () -> Task<Value, any Error>) async throws -> Value {
        let task = tasks[key] ?? start()
        tasks[key] = task
        do {
            return try await task.value
        } catch {
            if tasks[key] == task {
                tasks[key] = nil
            }
            throw error
        }
    }
}

/// Remembers which stories the reader has seen, so feeds can skip them next time.
@MainActor
@Observable
final class SeenStore {
    private let key = "seenStories"
    @ObservationIgnored private let defaults: UserDefaults
    private(set) var list: SeenList
    /// Called after the reader changed the list on this device (not after a merge).
    @ObservationIgnored var onChange: (@MainActor () -> Void)?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        list = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(SeenList.self, from: $0) } ?? SeenList()
    }

    func markSeen(_ id: Int) {
        guard !list.contains(id) else {
            return
        }
        list.insert(id)
        save()
        onChange?()
    }

    /// Also on the other devices: the empty list wins merges against everything seen before.
    func forgetAll() {
        list = .forgotten(at: .now)
        save()
        onChange?()
    }

    /// Takes in the copy of another device.
    func merge(_ remote: SeenList) {
        let merged = list.merged(with: remote)
        guard merged != list else {
            return
        }
        list = merged
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: key)
        }
    }
}

/// The reader's saved stories, kept in a JSON file in Application Support.
@MainActor
@Observable
final class SavedStore {
    private(set) var list: SavedList
    /// Goes up with every change, so the Saved feed knows when to reload.
    private(set) var version = 0
    /// Called after the reader changed the list on this device (not after a merge).
    @ObservationIgnored var onChange: (@MainActor () -> Void)?
    @ObservationIgnored private let fileURL: URL

    init(fileURL: URL = SavedStore.defaultFileURL) {
        self.fileURL = fileURL
        list = (try? Data(contentsOf: fileURL)).flatMap { try? JSONDecoder().decode(SavedList.self, from: $0) } ?? SavedList()
    }

    static var defaultFileURL: URL {
        URL.applicationSupportDirectory.appending(path: "saved-stories.json")
    }

    func isSaved(_ id: Int) -> Bool {
        list.contains(id)
    }

    /// Saves or unsaves a story; returns true when it is saved afterwards.
    @discardableResult
    func toggle(_ story: Story) -> Bool {
        let isSaved = list.toggle(story)
        changed()
        onChange?()
        return isSaved
    }

    /// Takes in the copy of another device.
    func merge(_ remote: SavedList) {
        let merged = list.merged(with: remote)
        guard merged != list else {
            return
        }
        list = merged
        changed()
    }

    /// Stores fresh points and comment counts without counting as a change of the list.
    func refresh(with stories: [Story]) {
        list.refresh(with: stories)
        write()
    }

    private func changed() {
        version += 1
        write()
    }

    private func write() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(list).write(to: fileURL, options: .atomic)
        } catch {
            assertionFailure("Could not save the saved stories: \(error)")
        }
    }
}
