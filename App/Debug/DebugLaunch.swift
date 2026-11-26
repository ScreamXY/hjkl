#if DEBUG
import Foundation

/// Launch arguments for screenshots and manual checks in Debug builds, e.g.
/// `xcrun simctl launch <device> ch.screamxy.hjkl -hjkl.feed ask -hjkl.story 2 -hjkl.page 3 -hjkl.comments YES`
/// Comments: `-hjkl.thread 1 -hjkl.threadPage 2`. Settings: `-hjkl.settings YES`. Any preference
/// can be set the same way, e.g. `-commentsLayout list` or `-skipSeenStories NO`.
/// Release builds ignore them.
enum DebugLaunch {
    private static var defaults: UserDefaults { .standard }

    static var feed: Feed? {
        defaults.string(forKey: "hjkl.feed").flatMap(Feed.init(rawValue:))
    }

    static var storyIndex: Int? {
        defaults.object(forKey: "hjkl.story") == nil ? nil : defaults.integer(forKey: "hjkl.story")
    }

    static var pageIndex: Int? {
        defaults.object(forKey: "hjkl.page") == nil ? nil : defaults.integer(forKey: "hjkl.page")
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

    static var threadIndex: Int? {
        defaults.object(forKey: "hjkl.thread") == nil ? nil : defaults.integer(forKey: "hjkl.thread")
    }

    static var threadPage: Int? {
        defaults.object(forKey: "hjkl.threadPage") == nil ? nil : defaults.integer(forKey: "hjkl.threadPage")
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
