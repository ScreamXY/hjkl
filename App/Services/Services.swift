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
    private let extractor = ReaderExtractor()

    private var documents: [URL: Task<ReaderDocument?, Never>] = [:]
    private var previews: [URL: Task<URL?, Never>] = [:]
    private var commentTrees: [Int: Task<[Comment]?, Never>] = [:]

    /// The readable article, extracted once per URL.
    func document(for url: URL) async -> ReaderDocument? {
        if let task = documents[url] {
            return await task.value
        }
        let task = Task { await extractor.extract(url) }
        documents[url] = task
        return await task.value
    }

    func previewImage(for url: URL) async -> URL? {
        if let task = previews[url] {
            return await task.value
        }
        let client = client
        let task = Task.detached(priority: .utility) { await client.previewImage(for: url) }
        previews[url] = task
        return await task.value
    }

    /// The whole comment thread, with top-level comments in HN's ranked order.
    func comments(for story: Story) async -> [Comment]? {
        let id = story.discussionID
        if let task = commentTrees[id] {
            return await task.value
        }
        let client = client
        let knownRanking = story.storyID == nil ? story.rankedCommentIDs : []
        let task = Task.detached(priority: .userInitiated) { () -> [Comment]? in
            async let tree = try? client.itemTree(id)
            async let ranking: [Int] = knownRanking.isEmpty ? ((try? await client.item(id))?.kids ?? []) : knownRanking
            guard let root = await tree else {
                return nil
            }
            return CommentTree.build(from: root, rankedTopLevelIDs: await ranking)
        }
        commentTrees[id] = task
        let result = await task.value
        if result == nil {
            commentTrees[id] = nil // let a later attempt retry
        }
        return result
    }
}

/// Remembers which stories the reader has seen, so feeds can skip them next time.
@MainActor
@Observable
final class SeenStore {
    private let key = "seenStories"
    @ObservationIgnored private let defaults: UserDefaults
    private(set) var list: SeenList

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
    }

    func forgetAll() {
        list = SeenList()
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
        return isSaved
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
