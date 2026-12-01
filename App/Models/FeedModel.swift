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
    /// The last "load more" brought nothing because the requests failed.
    private(set) var loadMoreFailed = false
    private(set) var hiddenSeenCount = 0
    /// What the "all caught up" page says about the feed right now. Nil until it looked.
    private(set) var newStoryCheck: NewStoryCheck?
    /// The page on screen: a story id, or `endID`.
    var currentID: Int?
    /// The horizontal page of each story, as an index into its pages.
    var pageIndex: [Int: Int] = [:]
    /// The horizontal pages of each story, reported by its pager. No view reads them.
    @ObservationIgnored private(set) var pages: [Int: [StoryPage]] = [:]
    /// The day the Past feed shows.
    private(set) var day: Date

    @ObservationIgnored private var queue = FeedQueue(ids: [])
    @ObservationIgnored private var contents: [Int: StoryContent] = [:]
    @ObservationIgnored private var pastPage = 0
    @ObservationIgnored private var showsSeenStories = false
    @ObservationIgnored private var loadedSavedVersion = -1
    /// The Firebase list of the feed that the queue and the stories after the current one come
    /// from, with the time it was fetched. When it is old, `freshenIfStale` replaces them.
    @ObservationIgnored private var ranking: Ranking?
    /// The list the "all caught up" page last looked at. It changed no stories, so it does not
    /// count as `ranking`.
    @ObservationIgnored private var checkedRanking: Ranking?
    @ObservationIgnored private var isFreshening = false
    /// Goes up with every reload and "load more". A load that finishes under an older number
    /// was superseded (Refresh, another day, more stories) and its result is dropped.
    @ObservationIgnored private var generation = 0
    /// The page the reader moved to in each story, so it stays on screen when the pages around
    /// it change (the article arrives, the device rotates).
    @ObservationIgnored private var chosenPage: [Int: StoryPage] = [:]

    /// What a load brings. It is applied only when the load was not superseded.
    private struct Batch {
        var stories: [Story]
        var queue = FeedQueue(ids: [])
        var canLoadMore = false
        /// The ranking the queue was made from, when the load fetched one.
        var ranking: Ranking?
    }

    struct Ranking {
        let ids: [Int]
        let fetchedAt: Date
    }

    /// How many of the first stories of the feed's ranking the reader has not seen.
    struct NewStoryCheck: Equatable {
        let count: Int
        let checkedAt: Date
    }

    private var services: Services { .shared }

    init(feed: Feed) {
        self.feed = feed
        day = Calendar.current.date(byAdding: .day, value: -1, to: .now) ?? .now
    }

    // MARK: Loading

    func loadIfNeeded() async {
        if phase == .idle || (feed == .saved && loadedSavedVersion != services.saved.version) {
            await reload()
        } else {
            await freshenIfStale()
        }
    }

    /// Seen stories are left out of the queue (the setting, unless the reader asked for them).
    private var hidesSeen: Bool {
        feed.hidesSeenStories && Preferences.skipsSeenStories && !showsSeenStories
    }

    func reload(includingSeen: Bool = false) async {
        generation += 1
        let generation = generation
        showsSeenStories = includingSeen
        isLoadingMore = false
        loadMoreFailed = false
        phase = .loading
        do {
            let batch = try await firstBatch()
            guard generation == self.generation else {
                return
            }
            let ids = Set(batch.stories.map(\.id))
            stories = batch.stories
            queue = batch.queue
            canLoadMore = batch.canLoadMore
            hiddenSeenCount = batch.queue.hiddenSeenCount
            ranking = batch.ranking
            newStoryCheck = nil
            pastPage = 0
            pageIndex = [:]
            chosenPage = [:]
            // The pagers of stories that stay on screen do not report their pages again.
            pages = pages.filter { ids.contains($0.key) }
            contents = contents.filter { ids.contains($0.key) }
            updateContents(with: batch.stories)
            phase = .loaded
            currentID = batch.stories.first?.id ?? Self.endID
            #if DEBUG
            DebugLaunch.apply(to: self)
            #endif
            storyDidAppear(currentID)
        } catch {
            guard generation == self.generation else {
                return
            }
            if !stories.isEmpty {
                phase = .loaded
            } else if Task.isCancelled {
                // The screen went away while loading (another tab): load again when it is back.
                phase = .idle
            } else {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    private func firstBatch() async throws -> Batch {
        let client = services.client
        switch feed {
        case .saved:
            loadedSavedVersion = services.saved.version
            refreshSavedStories()
            return Batch(stories: services.saved.list.stories)
        case .past:
            let result = try await client.stories(on: day, page: 0, perPage: Self.batchSize)
            return Batch(stories: result.stories, canLoadMore: result.hasMore)
        case .comments:
            let comments = try await client.latestComments(before: nil, count: Self.batchSize)
            return Batch(stories: comments, canLoadMore: !comments.isEmpty)
        default:
            let ranking = try await fetchRanking()
            let queue = FeedQueue(ids: ranking.ids, seen: services.seen.list.all, hideSeen: hidesSeen)
            var batch = try await batch(from: queue, client: client)
            batch.ranking = ranking
            return batch
        }
    }

    private func nextBatch() async throws -> Batch {
        let client = services.client
        switch feed {
        case .saved:
            return Batch(stories: [])
        case .past:
            let result = try await client.stories(on: day, page: pastPage + 1, perPage: Self.batchSize)
            return Batch(stories: result.stories, canLoadMore: result.hasMore)
        case .comments:
            let oldest = stories.last.map { Int($0.date.timeIntervalSince1970) }
            let comments = try await client.latestComments(before: oldest, count: Self.batchSize)
            return Batch(stories: comments, canLoadMore: !comments.isEmpty)
        default:
            // The ranking of now, not the one from the first load, which may be hours old.
            // Without it (offline), the old queue still works.
            guard let ranking = try? await fetchRanking() else {
                return try await batch(from: queue, client: client)
            }
            let queue = FeedQueue(ids: ranking.ids, seen: services.seen.list.all, hideSeen: hidesSeen, shown: Set(stories.map(\.id)))
            var batch = try await batch(from: queue, client: client)
            batch.ranking = ranking
            return batch
        }
    }

    private func fetchRanking() async throws -> Ranking {
        let ids = try await services.client.ids(for: feed)
        return Ranking(ids: ids, fetchedAt: .now)
    }

    /// Loads the next stories of a queue and returns them with the queue that is left. Ids
    /// whose request failed go back to its front, so they come with the next batch. Throws
    /// when the whole batch failed.
    private func batch(from queue: FeedQueue, client: HNClient, count: Int = FeedModel.batchSize) async throws -> Batch {
        var queue = queue
        let loaded = await client.stories(queue.next(count))
        if loaded.stories.isEmpty, let error = loaded.error {
            throw error
        }
        queue.putBack(loaded.failedIDs)
        return Batch(stories: loaded.stories, queue: queue, canLoadMore: !queue.isEmpty)
    }

    func loadMore() async {
        // Not during a reload: its result replaces the list this batch would be added to.
        guard canLoadMore, !isLoadingMore, phase == .loaded else {
            return
        }
        // A new number, so a freshening or check that is still running is dropped.
        generation += 1
        let generation = generation
        isLoadingMore = true
        loadMoreFailed = false
        let batch = try? await nextBatch()
        guard generation == self.generation else {
            return
        }
        isLoadingMore = false
        guard let batch else {
            loadMoreFailed = true
            return
        }
        if feed == .past {
            pastPage += 1
        }
        queue = batch.queue
        canLoadMore = batch.canLoadMore
        if let ranking = batch.ranking {
            self.ranking = ranking
            hiddenSeenCount = batch.queue.hiddenSeenCount
        }
        newStoryCheck = nil
        let known = Set(stories.map(\.id))
        let fresh = batch.stories.filter { !known.contains($0.id) }
        stories.append(contentsOf: fresh)
        // Not animated: in an animated update the scroll view keeps the "all caught up" page
        // in view while the new stories go in before it, scrolls to it, and the pager commits
        // that page again. Unanimated, the offset stays and now shows the first new story.
        if let first = fresh.first {
            currentID = first.id
        }
    }

    // MARK: Freshness

    /// After a break (back in the app, back in this tab) with a ranking older than half an
    /// hour: the story on screen and the ones before it stay, the ones after it follow the
    /// ranking of now. On the "all caught up" page it looks for new stories instead.
    func freshenIfStale() async {
        guard feed.firebaseList != nil, phase == .loaded, !isLoadingMore, !isFreshening,
              let ranking, FeedFreshness.isStale(fetchedAt: ranking.fetchedAt)
        else {
            return
        }
        guard currentID != Self.endID, currentIndex != nil else {
            await checkForNewStories()
            return
        }
        let generation = generation
        isFreshening = true
        defer { isFreshening = false }
        guard let fresh = try? await fetchRanking(), generation == self.generation, let index = currentIndex else {
            return
        }
        let kept = Set(stories[...index].map(\.id))
        let freshQueue = FeedQueue(ids: fresh.ids, seen: services.seen.list.all, hideSeen: hidesSeen, shown: kept)
        let room = stories.count - kept.count
        var loaded: Batch? = Batch(stories: [], queue: freshQueue, canLoadMore: !freshQueue.isEmpty)
        if room > 0 {
            loaded = try? await batch(from: freshQueue, client: services.client, count: room)
        }
        // The reader may have moved on meanwhile; the stories up to the current one stay.
        guard let batch = loaded, generation == self.generation, !isLoadingMore, let current = currentIndex else {
            return
        }
        stories = FeedFreshness.replacingUpcoming(in: stories, after: current, with: batch.stories)
        // Fewer fresh stories fit when the reader moved on; the others go back to the queue.
        let placed = Set(stories.map(\.id))
        var upcoming = batch.queue
        upcoming.putBack(batch.stories.map(\.id).filter { !placed.contains($0) })
        queue = upcoming
        canLoadMore = !upcoming.isEmpty
        hiddenSeenCount = batch.queue.hiddenSeenCount
        self.ranking = fresh
        newStoryCheck = nil
        let ids = Set(stories.map(\.id))
        pages = pages.filter { ids.contains($0.key) }
        contents = contents.filter { ids.contains($0.key) }
        pageIndex = pageIndex.filter { ids.contains($0.key) }
        chosenPage = chosenPage.filter { ids.contains($0.key) }
        updateContents(with: batch.stories)
        storyDidAppear(currentID)
    }

    /// For the "all caught up" page: how many of the first stories of the ranking of now the
    /// reader has not seen. Uses a ranking from the last minute when there is one.
    func checkForNewStories() async {
        guard feed.firebaseList != nil, phase == .loaded else {
            return
        }
        let generation = generation
        let latest: Ranking
        let recent = [ranking, checkedRanking].compactMap { $0 }.max { $0.fetchedAt < $1.fetchedAt }
        if let recent, Date.now.timeIntervalSince(recent.fetchedAt) < 60 {
            latest = recent
        } else {
            guard let fresh = try? await fetchRanking(), generation == self.generation else {
                return
            }
            latest = fresh
            checkedRanking = fresh
        }
        // Only for the page that asked: "load more" may have moved the reader on meanwhile.
        guard currentID == Self.endID else {
            return
        }
        let count = FeedFreshness.newStoryCount(in: latest.ids, first: Self.batchSize, seen: services.seen.list.all, shown: Set(stories.map(\.id)))
        newStoryCheck = NewStoryCheck(count: count, checkedAt: latest.fetchedAt)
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

    /// Gives the cached content of each story its fresh copy (points, comment count). The
    /// pages show the story of their content, not the one in `stories`.
    private func updateContents(with fresh: [Story]) {
        for story in fresh {
            contents[story.id]?.update(story)
        }
    }

    /// Marks the story as seen and starts loading it and its neighbours.
    func storyDidAppear(_ id: Int?) {
        if id == Self.endID {
            Task { await checkForNewStories() }
            return
        }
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
                // Only a first try: a failed article is tried again when its story is on screen.
                if offset == 0, content.reader == .idle {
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
            let fresh = await services.client.stories(ids).stories
            services.saved.refresh(with: fresh)
            let byID = Dictionary(fresh.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            stories = stories.map { byID[$0.id] ?? $0 }
            updateContents(with: stories)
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
        let count = pages[id]?.count ?? 1
        let target = min(max((pageIndex[id] ?? 0) + delta, 0), count - 1)
        withAnimation(.snappy) {
            showPage(target, of: id)
        }
    }

    func moveToPage(atStart: Bool) {
        guard let id = currentID, id != Self.endID else {
            return
        }
        withAnimation(.snappy) {
            showPage(atStart ? 0 : max((pages[id]?.count ?? 1) - 1, 0), of: id)
        }
    }

    /// The reader moved to a page of a story (swipe or key).
    func showPage(_ index: Int, of id: Int) {
        pageIndex[id] = index
        if let pages = pages[id], pages.indices.contains(index) {
            chosenPage[id] = pages[index]
        }
    }

    /// The pager of a story reports its pages. When they changed, the page the reader chose
    /// keeps its place: without this, the index would point at another page as soon as the
    /// article pages take the place of "Opening the article…".
    func setPages(_ new: [StoryPage], of id: Int) {
        guard pages[id] != new else {
            return
        }
        pages[id] = new
        guard let index = pageIndex[id], let chosen = chosenPage[id] else {
            return
        }
        let target = chosen.index(in: new) ?? min(index, max(new.count - 1, 0))
        if new.indices.contains(target) {
            chosenPage[id] = new[target]
        }
        if target != index {
            pageIndex[id] = target
        }
    }

    var currentStory: Story? {
        currentIndex.map { stories[$0] }
    }
}
