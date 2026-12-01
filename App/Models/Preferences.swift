import Foundation

/// User settings, stored in `UserDefaults`. Views use the keys with `@AppStorage`; models read
/// them through the helpers. The defaults are registered at launch.
enum Preferences {
    static let skipSeenStories = "skipSeenStories"
    static let showsSummaries = "showsSummaries"
    static let commentsLayout = "commentsLayout"
    static let syncsWithICloud = "syncsWithICloud"

    static func register() {
        UserDefaults.standard.register(defaults: [
            skipSeenStories: true,
            showsSummaries: true,
            commentsLayout: CommentsLayout.pages.rawValue,
            syncsWithICloud: true,
        ])
    }

    static var skipsSeenStories: Bool { UserDefaults.standard.bool(forKey: skipSeenStories) }
    static var summariesEnabled: Bool { UserDefaults.standard.bool(forKey: showsSummaries) }
    static var iCloudSyncEnabled: Bool { UserDefaults.standard.bool(forKey: syncsWithICloud) }
}

/// How the comments screen shows a thread.
enum CommentsLayout: String, CaseIterable, Identifiable {
    /// One comment per screen: up/down for threads, left/right for replies.
    case pages
    /// The classic threaded list.
    case list

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pages: "Pages"
        case .list: "List"
        }
    }

    var systemImage: String {
        switch self {
        case .pages: "rectangle.stack"
        case .list: "list.bullet.indent"
        }
    }
}
