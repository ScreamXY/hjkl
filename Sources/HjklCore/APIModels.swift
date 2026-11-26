import Foundation

/// An item from the official Firebase API (https://github.com/HackerNews/API).
public struct FirebaseItem: Decodable, Hashable, Sendable {
    public var id: Int
    public var type: String?
    public var by: String?
    public var time: Int?
    public var title: String?
    public var url: String?
    public var text: String?
    public var score: Int?
    public var descendants: Int?
    public var kids: [Int]?
    public var deleted: Bool?
    public var dead: Bool?

    /// Nil for deleted, dead or untitled items, which the feeds skip.
    public var story: Story? {
        guard deleted != true, dead != true, let title, !title.isEmpty else {
            return nil
        }
        return Story(
            id: id,
            kind: Story.kind(type: type, title: title),
            title: title,
            url: url.flatMap(URL.init(string:)),
            author: by,
            points: score,
            commentCount: descendants,
            date: Date(timeIntervalSince1970: TimeInterval(time ?? 0)),
            textHTML: text,
            rankedCommentIDs: kids ?? []
        )
    }
}

/// One hit of the Algolia HN search API (https://hn.algolia.com/api).
public struct AlgoliaHit: Decodable, Hashable, Sendable {
    public var objectID: String
    public var title: String?
    public var url: String?
    public var author: String?
    public var points: Int?
    public var numComments: Int?
    public var storyText: String?
    public var commentText: String?
    public var createdAtI: Int
    public var storyID: Int?
    public var storyTitle: String?
    public var storyURL: String?
    public var tags: [String]?

    enum CodingKeys: String, CodingKey {
        case objectID, title, url, author, points
        case numComments = "num_comments"
        case storyText = "story_text"
        case commentText = "comment_text"
        case createdAtI = "created_at_i"
        case storyID = "story_id"
        case storyTitle = "story_title"
        case storyURL = "story_url"
        case tags = "_tags"
    }

    public var story: Story? {
        guard let id = Int(objectID) else {
            return nil
        }
        let date = Date(timeIntervalSince1970: TimeInterval(createdAtI))
        if let commentText {
            return Story(
                id: id,
                kind: .comment,
                title: storyTitle ?? "Comment",
                url: storyURL.flatMap(URL.init(string:)),
                author: author,
                date: date,
                textHTML: commentText,
                storyID: storyID,
                storyTitle: storyTitle
            )
        }
        guard let title, !title.isEmpty else {
            return nil
        }
        let type = tags?.contains("job") == true ? "job" : tags?.contains("poll") == true ? "poll" : "story"
        return Story(
            id: id,
            kind: Story.kind(type: type, title: title),
            title: title,
            url: url.flatMap(URL.init(string:)),
            author: author,
            points: points,
            commentCount: numComments,
            date: date,
            textHTML: storyText
        )
    }
}

public struct AlgoliaSearchResponse: Decodable, Sendable {
    public var hits: [AlgoliaHit]
    public var page: Int?
    public var nbPages: Int?
}

/// A node of the full item tree from Algolia's `/items/<id>`: the story with all comments nested.
/// Children come oldest first, not in HN's ranked order.
public struct AlgoliaItem: Decodable, Hashable, Sendable {
    public var id: Int
    public var type: String?
    public var author: String?
    public var title: String?
    public var url: String?
    public var text: String?
    public var points: Int?
    public var createdAtI: Int?
    public var parentID: Int?
    public var children: [AlgoliaItem]

    enum CodingKeys: String, CodingKey {
        case id, type, author, title, url, text, points, children
        case createdAtI = "created_at_i"
        case parentID = "parent_id"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(Int.self, forKey: .id)
        type = try container.decodeIfPresent(String.self, forKey: .type)
        author = try container.decodeIfPresent(String.self, forKey: .author)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        url = try container.decodeIfPresent(String.self, forKey: .url)
        text = try container.decodeIfPresent(String.self, forKey: .text)
        points = try container.decodeIfPresent(Int.self, forKey: .points)
        createdAtI = try container.decodeIfPresent(Int.self, forKey: .createdAtI)
        parentID = try container.decodeIfPresent(Int.self, forKey: .parentID)
        children = try container.decodeIfPresent([AlgoliaItem].self, forKey: .children) ?? []
    }

    public init(
        id: Int,
        type: String? = "comment",
        author: String?,
        text: String?,
        createdAtI: Int? = nil,
        children: [AlgoliaItem] = []
    ) {
        self.id = id
        self.type = type
        self.author = author
        self.title = nil
        self.url = nil
        self.text = text
        self.points = nil
        self.createdAtI = createdAtI
        self.parentID = nil
        self.children = children
    }
}
