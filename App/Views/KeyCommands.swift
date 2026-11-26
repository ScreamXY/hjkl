import SwiftUI

/// What a key press means in a two-axis pager (stories or comment threads up/down, pages
/// left/right). The same keys work in the feed and in the comments.
enum PagerCommand: Equatable {
    case next
    case previous
    case first
    case last
    case nextPage
    case previousPage
    case firstPage
    case lastPage
    /// Any other plain letter or symbol; each screen decides what it does.
    case character(String)
}

/// Turns key presses into pager commands: arrows, PgUp/PgDn, Space, Home/End and Vim keys
/// (`j k h l`, `gg`, `G`, `0`, `$`).
struct KeyInterpreter {
    private var pendingG: Date?

    mutating func command(for press: KeyPress) -> PagerCommand? {
        let shift = press.modifiers.contains(.shift)
        switch press.key {
        case .downArrow, .pageDown: return .next
        case .upArrow, .pageUp: return .previous
        case .space: return shift ? .previous : .next
        case .rightArrow: return .nextPage
        case .leftArrow: return .previousPage
        case .home: return .firstPage
        case .end: return .lastPage
        default: break
        }
        guard press.modifiers.subtracting(.shift).isEmpty else {
            return nil
        }
        switch press.characters {
        case "j": return .next
        case "k": return .previous
        case "l": return .nextPage
        case "h": return .previousPage
        case "0", "^": return .firstPage
        case "$": return .lastPage
        case "G": return .last
        case "g":
            // Vim's "gg": two g presses jump to the first item.
            if let pendingG, Date.now.timeIntervalSince(pendingG) < 0.8 {
                self.pendingG = nil
                return .first
            }
            pendingG = .now
            return .character("g")
        case "":
            return nil
        default:
            return .character(press.characters)
        }
    }
}
