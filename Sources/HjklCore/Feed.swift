import Foundation

/// The lists that hjkl shows: Hacker News feeds and the reader's saved stories. On iPhone the
/// first four are tabs and the rest sit under the system "More" tab; on iPad and Mac all of them
/// are in the tab bar or sidebar.
public enum Feed: String, CaseIterable, Identifiable, Hashable, Sendable {
    case top
    case new
    case ask
    case show
    case saved
    case past
    case jobs
    case comments

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .top: "Top"
        case .new: "New"
        case .ask: "Ask"
        case .show: "Show"
        case .saved: "Saved"
        case .past: "Past"
        case .jobs: "Jobs"
        case .comments: "Comments"
        }
    }

    public var systemImage: String {
        switch self {
        case .top: "flame"
        case .new: "sparkles"
        case .ask: "questionmark.bubble"
        case .show: "hammer"
        case .saved: "bookmark"
        case .past: "calendar"
        case .jobs: "briefcase"
        case .comments: "text.bubble"
        }
    }

    /// The Firebase list name, or nil when the feed comes from Algolia search.
    public var firebaseList: String? {
        switch self {
        case .top: "topstories"
        case .new: "newstories"
        case .ask: "askstories"
        case .show: "showstories"
        case .jobs: "jobstories"
        case .saved, .past, .comments: nil
        }
    }

    /// Lists where stories you have already seen are skipped, so each visit starts fresh.
    public var hidesSeenStories: Bool {
        switch self {
        case .top, .new, .ask, .show, .jobs: true
        case .saved, .past, .comments: false
        }
    }
}
