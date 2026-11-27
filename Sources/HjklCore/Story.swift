import Foundation

/// One page in a vertical feed: a story, an Ask/Show/job post, or (in the Comments feed) a
/// single comment with a link to its story.
public struct Story: Identifiable, Hashable, Codable, Sendable {
    public enum Kind: String, Hashable, Codable, Sendable {
        case story
        case ask
        case show
        case job
        case poll
        case comment
    }

    public let id: Int
    public var kind: Kind
    public var title: String
    public var url: URL?
    public var author: String?
    public var points: Int?
    public var commentCount: Int?
    public var date: Date
    /// HN's own HTML: the text of Ask HN posts, jobs and comments.
    public var textHTML: String?
    /// Top-level comment ids in HN's ranked order (Firebase `kids`). Empty when unknown.
    public var rankedCommentIDs: [Int]
    /// For a comment: the story it belongs to.
    public var storyID: Int?
    public var storyTitle: String?

    public init(
        id: Int,
        kind: Kind,
        title: String,
        url: URL? = nil,
        author: String? = nil,
        points: Int? = nil,
        commentCount: Int? = nil,
        date: Date,
        textHTML: String? = nil,
        rankedCommentIDs: [Int] = [],
        storyID: Int? = nil,
        storyTitle: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.url = url
        self.author = author
        self.points = points
        self.commentCount = commentCount
        self.date = date
        self.textHTML = textHTML
        self.rankedCommentIDs = rankedCommentIDs
        self.storyID = storyID
        self.storyTitle = storyTitle
    }

    /// The host without a leading "www.", e.g. "nextcloud.com".
    public var domain: String? {
        guard let host = url?.host(percentEncoded: false)?.lowercased() else {
            return nil
        }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// The story whose discussion this page opens: itself, or the parent story of a comment.
    public var discussionID: Int { storyID ?? id }

    public var discussionURL: URL {
        URL(string: "https://news.ycombinator.com/item?id=\(discussionID)")!
    }

    /// The link a share button should use: the article, or the HN page for text posts.
    public var shareURL: URL { url ?? discussionURL }

    /// True when the linked page is probably not HTML, so a reader view makes no sense.
    public var linksToDocument: Bool {
        guard let ext = url?.pathExtension.lowercased() else {
            return false
        }
        return ["pdf", "png", "jpg", "jpeg", "gif", "mp4", "mov", "zip"].contains(ext)
    }

    /// Classifies a Firebase/Algolia story by its type and title prefix.
    public static func kind(type: String?, title: String) -> Kind {
        switch type {
        case "job": return .job
        case "poll": return .poll
        case "comment": return .comment
        default: break
        }
        if title.hasPrefix("Ask HN:") || title.hasPrefix("Tell HN:") {
            return .ask
        }
        if title.hasPrefix("Show HN:") {
            return .show
        }
        return .story
    }
}

extension URL {
    /// True for http and https links, which hjkl shows in its web sheet. Everything else
    /// (mailto, tel, app links) belongs to the system.
    public var isWebLink: Bool {
        ["http", "https"].contains(scheme?.lowercased())
    }
}
