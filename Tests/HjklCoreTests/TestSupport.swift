import Foundation
@testable import HjklCore

/// A story for tests. With `text` it is an Ask HN post with comment ids.
func story(_ id: Int, points: Int? = nil, text: String? = nil) -> Story {
    Story(id: id, kind: .story, title: "Story \(id)", url: URL(string: "https://e.com/\(id)"), points: points, date: Date(timeIntervalSince1970: 0), textHTML: text, rankedCommentIDs: text == nil ? [] : [1, 2, 3])
}

func date(_ seconds: TimeInterval) -> Date {
    Date(timeIntervalSince1970: seconds)
}
