import Foundation
import Observation
import SwiftUI

/// One feed (Top, New, Ask, …) as a finite list of full-screen stories. A batch has 30
/// stories; after the last one the "all caught up" page asks before loading more.
@MainActor
@Observable
final class FeedModel {
    enum Phase: Equatable {
        case idle
        case loading
        case loaded
        case failed(String)
    }

    static let batchSize = 30
    /// Scroll id of the "all caught up" page after the last story.
    static let endID = -1

    let feed: Feed
    private(set) var phase: Phase = .idle
    private(set) var stories: [Story] = []
    private(set) var canLoadMore = false
    private(set) var isLoadingMore = false
    private(set) var hiddenSeenCount = 0
    /// The page on screen: a story id, or `endID`.
    var currentID: Int?
    /// The horizontal page of each story.
    var pageIndex: [Int: Int] = [:]
    /// Number of horizontal pages of each story, reported by its pager.
    var pageCount: [Int: Int] = [:]
    /// The day the Past feed shows.
    private(set) var day: Date

    @ObservationIgnored private var queue = FeedQueue(ids: [])
    @ObservationIgnored private var contents: [Int: StoryContent] = [:]
    @ObservationIgnored private var pastPage = 0
    @ObservationIgnored private var showsSeenStories = false
    @ObservationIgnored private var loadedSavedVersion = -1

    private var services: Services { .shared }

    init(feed: Feed) {
        self.feed = feed
        day = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
    }

    // MARK: Loading

    func loadIfNeeded() async {
        if phase == .idle || (feed == .saved && loadedSavedVersion != services.saved.version) {
            await reload()
        }
    }

    func reload(includingSeen: Bool = false) async {
        showsSeenStories = includingSeen
        phase = .loading
        do {
            let batch = try await firstBatch()
            stories = batch
            pageIndex = [:]
            pageCount = [:]
            contents = contents.filter { id, _ in batch.contains { $0.id == id } }
            phase = .loaded
            currentID = batch.first?.id ?? Self.endID
            #if DEBUG
            DebugLaunch.apply(to: self)
            #endif
            storyDidAppear(currentID)
        } catch {
            phase = stories.isEmpty ? .failed(error.localizedDescription) : .loaded
        }
    }

    private func firstBatch() async throws -> [Story] {
        let client = services.client
        switch feed {
        case .saved:
            loadedSavedVersion = services.saved.version
            canLoadMore = false
            hiddenSeenCount = 0
            refreshSavedStories()
            return services.saved.list.stories
        case .past:
            pastPage = 0
            let result = try await client.stories(on: day, page: 0, perPage: Self.batchSize)
            canLoadMore = result.hasMore
            hiddenSeenCount = 0
            return result.stories
        case .comments:
            let comments = try await client.latestComments(before: nil, count: Self.batchSize)
            canLoadMore = !comments.isEmpty
            hiddenSeenCount = 0
            return comments
        default:
            let ids = try await client.ids(for: feed)
            queue = FeedQueue(ids: ids, seen: services.seen.list.all, hideSeen: feed.hidesSeenStories && Preferences.skipsSeenStories && !showsSeenStories)
            hiddenSeenCount = queue.hiddenSeenCount
            let batch = await client.stories(queue.next(Self.batchSize))
            canLoadMore = !queue.isEmpty
            return batch
        }
    }

    func loadMore() async {
        guard canLoadMore, !isLoadingMore else {
            return
        }
        isLoadingMore = true
        defer { isLoadingMore = false }
        let client = services.client
        var more: [Story] = []
        do {
            switch feed {
            case .past:
                let result = try await client.stories(on: day, page: pastPage + 1, perPage: Self.batchSize)
                pastPage += 1
                more = result.stories
                canLoadMore = result.hasMore
            case .comments:
                let oldest = stories.last.map { Int($0.date.timeIntervalSince1970) }
                more = try await client.latestComments(before: oldest, count: Self.batchSize)
                canLoadMore = !more.isEmpty
            case .saved:
                return
            default:
                more = await client.stories(queue.next(Self.batchSize))
                canLoadMore = !queue.isEmpty
            }
        } catch {
            return
        }
        let known = Set(stories.map(\.id))
        let fresh = more.filter { !known.contains($0.id) }
        stories.append(contentsOf: fresh)
        if let first = fresh.first {
            withAnimation(.snappy) {
                currentID = first.id
            }
        }
    }

    func changeDay(by days: Int) async {
        guard feed == .past, let next = Calendar.current.date(byAdding: .day, value: days, to: day), next <= .now else {
            return
        }
        day = next
        stories = []
        await reload()
    }

    // MARK: Story content

    func content(for story: Story) -> StoryContent {
        if let content = contents[story.id] {
            return content
        }
        let content = StoryContent(story: story)
        contents[story.id] = content
        return content
    }

    /// Marks the story as seen and starts loading it and its neighbours.
    func storyDidAppear(_ id: Int?) {
        guard let id, let index = stories.firstIndex(where: { $0.id == id }) else {
            return
        }
        services.seen.markSeen(id)
        let current = content(for: stories[index])
        Task { await current.activate() }
        let upcoming = stories[(index + 1)...].prefix(3)
        for (offset, story) in upcoming.enumerated() {
            let content = content(for: story)
            Task {
                await content.prefetchPreview()
                if offset == 0 {
                    await content.loadReader()
                }
            }
        }
    }

    /// Updates points and comment counts of saved stories without moving anything on screen.
    private func refreshSavedStories() {
        let ids = services.saved.list.stories.map(\.id)
        guard !ids.isEmpty else {
            return
        }
        Task {
            let fresh = await services.client.stories(ids)
            services.saved.refresh(with: fresh)
            let byID = Dictionary(fresh.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            stories = stories.map { byID[$0.id] ?? $0 }
        }
    }

    // MARK: Saving

    func isSaved(_ story: Story) -> Bool {
        services.saved.isSaved(story.id)
    }

    @discardableResult
    func toggleSaved(_ story: Story) -> Bool {
        services.saved.toggle(story)
    }

    // MARK: Navigation (gestures, arrow keys, vim keys)

    var currentIndex: Int? {
        currentID.flatMap { id in stories.firstIndex { $0.id == id } }
    }

    /// "3 / 30" for the header.
    var positionText: String? {
        guard let index = currentIndex else {
            return nil
        }
        return "\(index + 1) / \(stories.count)"
    }

    func moveStory(by delta: Int) {
        let ids = stories.map(\.id) + [Self.endID]
        let index = currentID.flatMap { ids.firstIndex(of: $0) } ?? 0
        let target = min(max(index + delta, 0), ids.count - 1)
        withAnimation(.snappy) {
            currentID = ids[target]
        }
    }

    func moveToStory(atStart: Bool) {
        guard let id = atStart ? stories.first?.id : stories.last?.id else {
            return
        }
        withAnimation(.snappy) {
            currentID = id
        }
    }

    func movePage(by delta: Int) {
        guard let id = currentID, id != Self.endID else {
            return
        }
        let count = pageCount[id] ?? 1
        let target = min(max((pageIndex[id] ?? 0) + delta, 0), count - 1)
        withAnimation(.snappy) {
            pageIndex[id] = target
        }
    }

    func moveToPage(atStart: Bool) {
        guard let id = currentID, id != Self.endID else {
            return
        }
        withAnimation(.snappy) {
            pageIndex[id] = atStart ? 0 : max((pageCount[id] ?? 1) - 1, 0)
        }
    }

    var currentStory: Story? {
        currentIndex.map { stories[$0] }
    }
}
