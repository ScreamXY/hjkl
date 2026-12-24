import Foundation

/// Prompts for the on-device TL;DR page (Apple Foundation Models). The on-device model has a
/// small context window (4096 tokens on OS 26), so the inputs are cut to a character budget.
public enum SummaryPrompt {
    public static let instructions = """
        You summarize web articles and Hacker News discussions for a reader app. \
        Write 3 to 5 short bullet points in plain, simple English. \
        Start every bullet with "- ". No title, no introduction, no closing sentence. \
        Only use facts from the text you are given.
        """

    public static func article(title: String, text: String, limit: Int = 6_000) -> String {
        """
        Summarize the key points of this article.

        Title: \(title)

        \(clip(text, to: limit))
        """
    }

    /// Top-level comments in ranked order, each shortened, until the budget is used.
    public static func discussion(title: String, comments: [Comment], limit: Int = 6_000) -> String {
        var budget = limit
        var lines: [String] = []
        for comment in comments where !comment.isRemoved {
            let text = HNHTML.plainText(from: comment.textHTML ?? "")
            let line = "- " + clip(HNHTML.collapsingWhitespace(text), to: 500)
            guard budget - line.count > 0 else {
                break
            }
            budget -= line.count
            lines.append(line)
        }
        return """
            These are the top comments on Hacker News about "\(title)". \
            Summarize what the commenters think: the main opinions, where they disagree, and useful facts they add.

            \(lines.joined(separator: "\n"))
            """
    }

    /// Bullet lines from the model's answer, without their markers.
    public static func bullets(from response: String) -> [String] {
        response
            .split(whereSeparator: \.isNewline)
            .map { line in
                line.trimmingCharacters(in: .whitespaces)
                    .replacing(/^(?:(?:[-–—•*·]|\d+[.)])\s*)+/, with: "")
                    .trimmingCharacters(in: .whitespaces)
            }
            .filter { !$0.isEmpty && !$0.hasSuffix(":") }
    }

    static func clip(_ text: String, to limit: Int) -> String {
        guard text.count > limit else {
            return text
        }
        let cut = text.prefix(limit)
        let end = cut.lastIndex(where: { ".!?".contains($0) }).map { cut.index(after: $0) } ?? cut.endIndex
        return String(cut[..<end]) + " …"
    }
}
