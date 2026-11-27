import Foundation

/// One horizontal page of a story: cover → TL;DR → article pages → top comments.
public enum StoryPage: Hashable, Sendable {
    case cover
    case summary
    /// "Opening the article…" or "No reader view": stands where the article pages go.
    case readerStatus
    case reader(Int)
    case discussion

    /// Where this page is in `pages`, after the pages of a story have changed (the article
    /// arrived, the TL;DR appeared, a rotation made more or fewer article pages). The status
    /// page and the first article page stand for each other, and an article page that no
    /// longer exists becomes the last one. Nil when nothing in `pages` stands for this page.
    public func index(in pages: [StoryPage]) -> Int? {
        if let index = pages.firstIndex(of: self) {
            return index
        }
        switch self {
        case .readerStatus:
            return pages.firstIndex(of: .reader(0))
        case .reader:
            return pages.lastIndex { page in
                if case .reader = page {
                    return true
                }
                return false
            } ?? pages.firstIndex(of: .readerStatus)
        case .cover, .summary, .discussion:
            return nil
        }
    }
}
