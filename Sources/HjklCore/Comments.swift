import Foundation

/// A comment with its replies, ready for display.
public struct Comment: Identifiable, Hashable, Sendable {
    public let id: Int
    public var author: String?
    public var textHTML: String?
    public var date: Date?
    public var replies: [Comment]

    /// Deleted or flagged comments keep their place when they have replies.
    public var isRemoved: Bool { author == nil || textHTML == nil }

    /// The replies below this comment, at any depth. Removed comments that stay only as
    /// placeholders for their replies are not counted, like on HN.
    public var descendantCount: Int {
        CommentTree.readableCount(replies)
    }
}

/// One visible row of a flattened comment thread.
public struct CommentRow: Identifiable, Hashable, Sendable {
    public var comment: Comment
    public var depth: Int
    public var isCollapsed: Bool
    /// The top-level comment this row belongs to; used to jump to the next thread.
    public var threadID: Int

    public var id: Int { comment.id }
}

public enum CommentTree {
    /// The comments someone can read, at any depth: removed placeholders are not counted.
    public static func readableCount(_ comments: [Comment]) -> Int {
        comments.reduce(0) { count, comment in
            count + (comment.isRemoved ? 0 : 1) + readableCount(comment.replies)
        }
    }

    /// Builds display comments from Algolia's tree. Top-level comments follow HN's ranking
    /// (`rankedTopLevelIDs` from Firebase `kids`) when given; the rest stay oldest first.
    /// Removed comments without replies are dropped.
    public static func build(from root: AlgoliaItem, rankedTopLevelIDs: [Int] = []) -> [Comment] {
        let comments = root.children.compactMap(comment(from:))
        guard !rankedTopLevelIDs.isEmpty else {
            return comments
        }
        let rank = Dictionary(rankedTopLevelIDs.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return comments.enumerated()
            .sorted { lhs, rhs in
                let left = rank[lhs.element.id] ?? Int.max
                let right = rank[rhs.element.id] ?? Int.max
                return left == right ? lhs.offset < rhs.offset : left < right
            }
            .map(\.element)
    }

    private static func comment(from item: AlgoliaItem) -> Comment? {
        let replies = item.children.compactMap(comment(from:))
        let comment = Comment(
            id: item.id,
            author: item.author,
            textHTML: item.text,
            date: item.createdAtI.map { Date(timeIntervalSince1970: TimeInterval($0)) },
            replies: replies
        )
        if comment.isRemoved && replies.isEmpty {
            return nil
        }
        return comment
    }

    /// Depth-first rows; the replies of collapsed comments are left out.
    public static func rows(for comments: [Comment], collapsed: Set<Int>) -> [CommentRow] {
        var rows: [CommentRow] = []
        func visit(_ comment: Comment, depth: Int, threadID: Int) {
            let isCollapsed = collapsed.contains(comment.id)
            rows.append(CommentRow(comment: comment, depth: depth, isCollapsed: isCollapsed, threadID: threadID))
            guard !isCollapsed else {
                return
            }
            for reply in comment.replies {
                visit(reply, depth: depth + 1, threadID: threadID)
            }
        }
        for comment in comments {
            visit(comment, depth: 0, threadID: comment.id)
        }
        return rows
    }
}
