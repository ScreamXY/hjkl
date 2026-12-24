import Foundation

/// One comment inside a thread, flattened for paging: a top-level comment or one of its
/// replies at any depth, with a short look at the comment it answers.
public struct ThreadEntry: Identifiable, Hashable, Sendable {
    public let id: Int
    public var author: String?
    public var date: Date?
    public var blocks: [ReaderBlock]
    public var depth: Int
    public var replyCount: Int
    public var parentAuthor: String?
    public var parentExcerpt: String?

    public var isRemoved: Bool { author == nil || blocks.isEmpty }
}

/// A top-level comment and all its replies, depth first — one vertical page in the comments
/// pager. The replies are its horizontal pages.
public struct CommentThread: Identifiable, Hashable, Sendable {
    public var entries: [ThreadEntry]

    public var id: Int { entries[0].id }
    public var root: ThreadEntry { entries[0] }
}

/// One horizontal page in the comments pager: a comment, or a part of a long one.
public struct CommentPage: Hashable, Sendable {
    public var entry: ThreadEntry
    public var blocks: [ReaderBlock]
    public var part: Int
    public var partCount: Int
}

extension CommentTree {
    /// Turns ranked top-level comments into threads for the comments pager.
    public static func threads(for comments: [Comment]) -> [CommentThread] {
        comments.map { root in
            var entries: [ThreadEntry] = []
            func visit(_ comment: Comment, depth: Int, parentAuthor: String?, parentExcerpt: String?) {
                let blocks = HNHTML.blocks(from: comment.textHTML ?? "")
                entries.append(ThreadEntry(
                    id: comment.id,
                    author: comment.author,
                    date: comment.date,
                    blocks: blocks,
                    depth: depth,
                    replyCount: comment.descendantCount,
                    parentAuthor: parentAuthor,
                    parentExcerpt: parentExcerpt
                ))
                guard !comment.replies.isEmpty else {
                    return
                }
                let excerpt = excerpt(of: blocks)
                for reply in comment.replies {
                    visit(reply, depth: depth + 1, parentAuthor: comment.author, parentExcerpt: excerpt)
                }
            }
            visit(root, depth: 0, parentAuthor: nil, parentExcerpt: nil)
            return CommentThread(entries: entries)
        }
    }

    static func excerpt(of blocks: [ReaderBlock], limit: Int = 140) -> String {
        let text = HNHTML.collapsingWhitespace(blocks.map(\.plainText).joined(separator: " "))
        guard text.count > limit else {
            return text
        }
        return String(text.prefix(limit)).trimmingCharacters(in: .whitespaces) + "…"
    }
}

extension CommentThread {
    /// Screen-sized pages for the whole thread. Long comments are split like article pages.
    public func pages(using paginator: ReaderPaginator) -> [CommentPage] {
        entries.flatMap { entry -> [CommentPage] in
            let parts = paginator.pages(for: entry.blocks).compactMap { page -> [ReaderBlock]? in
                if case .text(let blocks) = page {
                    return blocks
                }
                return nil
            }
            guard !parts.isEmpty else {
                return [CommentPage(entry: entry, blocks: [], part: 0, partCount: 1)]
            }
            return parts.enumerated().map { index, blocks in
                CommentPage(entry: entry, blocks: blocks, part: index, partCount: parts.count)
            }
        }
    }
}
