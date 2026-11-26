import Foundation

/// A hardware key press, without SwiftUI or UIKit types. The app builds it from SwiftUI's
/// `KeyPress` (Mac) or UIKit's `UIKey` (iPhone and iPad).
public struct KeyInput: Equatable, Sendable {
    public enum Special: Equatable, Sendable {
        case up, down, left, right, pageUp, pageDown, home, end, space, escape
    }

    public var special: Special?
    /// The typed text with Shift applied, e.g. "j", "G" or "$". Empty for special keys.
    public var characters: String
    public var shift: Bool
    /// Command, Control or Option is held. Such shortcuts belong to the system and the menus.
    public var hasCommandModifiers: Bool

    public init(special: Special? = nil, characters: String = "", shift: Bool = false, hasCommandModifiers: Bool = false) {
        self.special = special
        self.characters = characters
        self.shift = shift
        self.hasCommandModifiers = hasCommandModifiers
    }
}

/// What a key press means in a two-axis pager (stories or comment threads up/down, pages
/// left/right). The same keys work in the feed and in the comments.
public enum PagerCommand: Equatable, Sendable {
    case next
    case previous
    case first
    case last
    case nextPage
    case previousPage
    case firstPage
    case lastPage
    /// Escape: close the screen on top (the comments).
    case close
    /// Any other plain letter or symbol; each screen decides what it does.
    case character(String)

    /// Moves one step. Only these repeat while the key is held.
    public var isStep: Bool {
        switch self {
        case .next, .previous, .nextPage, .previousPage: true
        default: false
        }
    }
}

/// Turns key presses into pager commands: arrows, PgUp/PgDn, Space, Home/End and Vim keys
/// (`j k h l`, `gg`, `G`, `0`, `$`).
public struct KeyInterpreter: Sendable {
    /// The second g of "gg" must follow within this time.
    public static let doubleKeyInterval: TimeInterval = 0.8

    private var pendingG: Date?

    public init() {}

    /// The command for a key press. `isRepeat` is a repeat of a held key: only steps repeat
    /// (holding j moves on story by story); every other key acts once.
    public mutating func command(for input: KeyInput, isRepeat: Bool = false, now: Date = .now) -> PagerCommand? {
        guard let command = resolve(input, now: now, isRepeat: isRepeat) else {
            return nil
        }
        return !isRepeat || command.isStep ? command : nil
    }

    private mutating func resolve(_ input: KeyInput, now: Date, isRepeat: Bool) -> PagerCommand? {
        if let special = input.special {
            return switch special {
            case .down, .pageDown: .next
            case .up, .pageUp: .previous
            case .space: input.shift ? .previous : .next
            case .right: .nextPage
            case .left: .previousPage
            case .home: .firstPage
            case .end: .lastPage
            case .escape: .close
            }
        }
        guard !input.hasCommandModifiers else {
            return nil
        }
        switch input.characters {
        case "j": return .next
        case "k": return .previous
        case "l": return .nextPage
        case "h": return .previousPage
        case "0", "^": return .firstPage
        case "$": return .lastPage
        case "G": return .last
        case "g":
            // A held g must not turn into "gg".
            guard !isRepeat else {
                return nil
            }
            // Vim's "gg": two g presses jump to the first item.
            if let pendingG, now.timeIntervalSince(pendingG) < Self.doubleKeyInterval {
                self.pendingG = nil
                return .first
            }
            pendingG = now
            return .character("g")
        case "":
            return nil
        default:
            return .character(input.characters)
        }
    }
}
