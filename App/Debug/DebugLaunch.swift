#if DEBUG
import Foundation

/// Launch arguments for screenshots and manual checks in Debug builds, e.g.
/// `xcrun simctl launch <device> ch.screamxy.hjkl -hjkl.feed ask -hjkl.story 2 -hjkl.page 3 -hjkl.comments YES`
/// Comments: `-hjkl.thread 1 -hjkl.threadPage 2`. Without a story or thread, a page is one of the
/// first. Settings: `-hjkl.settings YES`. A slow
/// article: `-hjkl.readerDelay 5`. Any preference
/// can be set the same way, e.g. `-commentsLayout list` or `-skipSeenStories NO`.
/// Release builds ignore them.
enum DebugLaunch {
    private static var defaults: UserDefaults { .standard }

    /// The number given for a launch argument, or nil when the argument is not there.
    private static func number(_ key: String) -> Double? {
        defaults.object(forKey: key) == nil ? nil : defaults.double(forKey: key)
    }

    static var feed: Feed? {
        defaults.string(forKey: "hjkl.feed").flatMap(Feed.init(rawValue:))
    }

    /// The first story when only a page is given.
    static var storyIndex: Int? {
        number("hjkl.story").map { Int($0) } ?? pageIndex.map { _ in 0 }
    }

    static var pageIndex: Int? {
        number("hjkl.page").map { Int($0) }
    }

    static var opensComments: Bool {
        defaults.bool(forKey: "hjkl.comments")
    }

    static var showsShortcuts: Bool {
        defaults.bool(forKey: "hjkl.shortcuts")
    }

    static var showsSettings: Bool {
        defaults.bool(forKey: "hjkl.settings")
    }

    /// Seconds reader mode waits before it opens an article, to check the pages of a story
    /// while the article is still loading.
    static var readerDelay: Double? {
        number("hjkl.readerDelay")
    }

    /// The first thread when only a page is given.
    static var threadIndex: Int? {
        number("hjkl.thread").map { Int($0) } ?? threadPage.map { _ in 0 }
    }

    static var threadPage: Int? {
        number("hjkl.threadPage").map { Int($0) }
    }

    /// Moves freshly loaded comments to the thread and page named in the launch arguments.
    @MainActor
    static func apply(to model: CommentsModel) {
        guard let threadIndex, model.threads.indices.contains(threadIndex) else {
            return
        }
        let id = model.threads[threadIndex].id
        model.currentThreadID = id
        if let threadPage {
            model.pageIndex[id] = threadPage
        }
    }

    /// Moves a freshly loaded feed to the story and page named in the launch arguments.
    @MainActor
    static func apply(to model: FeedModel) {
        guard feed == nil || feed == model.feed, let storyIndex, model.stories.indices.contains(storyIndex) else {
            return
        }
        let id = model.stories[storyIndex].id
        model.currentID = id
        if let pageIndex {
            model.pageIndex[id] = pageIndex
        }
    }
}
#endif
