import Foundation

/// Shared, app-wide services and caches. Everything runs on the main actor; network work is
/// awaited, so the UI never blocks.
@MainActor
final class Services {
    static let shared = Services()

    let client = HNClient()
    let summarizer = Summarizer()
    let seen = SeenStore()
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
final class SeenStore {
    private let key = "seenStories"
    private let defaults: UserDefaults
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
        if let data = try? JSONEncoder().encode(list) {
            defaults.set(data, forKey: key)
        }
    }
}
