import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// Hardware keys for the pager screens. `KeyInterpreter` (HjklCore) decides what a key means;
// this file only gets the key presses to it.

extension View {
    /// Sends hardware key presses to `handle`, which returns whether it used the key. The Bool
    /// is true for repeats of a held key. `isActive` is false while a sheet covers the screen.
    ///
    /// On iPhone and iPad the keys come through UIKit's responder chain, not SwiftUI focus:
    /// iPadOS gives no keyboard focus to an app that was already running when hardware-keyboard
    /// mode started (seen on a freshly booted simulator; a keyboard attached after launch may do
    /// the same). Then `onKeyPress` never fired until the app restarted. A first responder gets
    /// key presses without the focus system. On the Mac, SwiftUI focus works and stays.
    func pagerKeys(isActive: Bool = true, handle: @escaping @MainActor (KeyInput, Bool) -> Bool) -> some View {
        #if os(iOS)
        background(KeyResponder(isActive: isActive, handle: handle))
        #else
        modifier(FocusedKeys(isActive: isActive, handle: handle))
        #endif
    }
}

extension KeyInput {
    init(_ press: KeyPress) {
        let special: Special? = switch press.key {
        case .downArrow: .down
        case .upArrow: .up
        case .leftArrow: .left
        case .rightArrow: .right
        case .pageDown: .pageDown
        case .pageUp: .pageUp
        case .home: .home
        case .end: .end
        case .space: .space
        case .escape: .escape
        default: nil
        }
        self.init(
            special: special,
            characters: special == nil ? press.characters : "",
            shift: press.modifiers.contains(.shift),
            hasCommandModifiers: !press.modifiers.isDisjoint(with: [.command, .control, .option])
        )
    }
}

#if os(macOS)
private struct FocusedKeys: ViewModifier {
    var isActive: Bool
    var handle: @MainActor (KeyInput, Bool) -> Bool
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onAppear { isFocused = true }
            .onKeyPress(phases: [.down, .repeat]) { press in
                isActive && handle(KeyInput(press), press.phase == .repeat) ? .handled : .ignored
            }
    }
}
#endif

#if os(iOS)
extension KeyInput {
    @MainActor
    init(_ key: UIKey) {
        let special: Special? = switch key.keyCode {
        case .keyboardDownArrow: .down
        case .keyboardUpArrow: .up
        case .keyboardLeftArrow: .left
        case .keyboardRightArrow: .right
        case .keyboardPageDown: .pageDown
        case .keyboardPageUp: .pageUp
        case .keyboardHome: .home
        case .keyboardEnd: .end
        case .keyboardSpacebar: .space
        case .keyboardEscape: .escape
        default: nil
        }
        self.init(
            special: special,
            characters: special == nil ? key.characters : "",
            shift: key.modifierFlags.contains(.shift),
            hasCommandModifiers: !key.modifierFlags.isDisjoint(with: [.command, .control, .alternate])
        )
    }
}

private struct KeyResponder: UIViewRepresentable {
    var isActive: Bool
    var handle: @MainActor (KeyInput, Bool) -> Bool

    func makeUIView(context: Context) -> KeyResponderView {
        KeyResponderView()
    }

    func updateUIView(_ view: KeyResponderView, context: Context) {
        view.handle = handle
        view.isActive = isActive
    }
}

/// An invisible view that becomes first responder while its screen is on top, and turns key
/// presses into `KeyInput`. Keys it does not use go on up the responder chain, so system and
/// SwiftUI shortcuts (like Escape for "Close") keep working.
private final class KeyResponderView: UIView {
    /// Delay before a held key repeats, and the time between repeats.
    private static let repeatDelay = Duration.milliseconds(450)
    private static let repeatInterval = Duration.milliseconds(110)

    var handle: @MainActor (KeyInput, Bool) -> Bool = { _, _ in false }
    var isActive = true {
        didSet {
            if isActive != oldValue {
                updateFirstResponder()
            }
        }
    }

    /// Presses this view used; their end and cancel events must not go up the chain either.
    private var usedPresses: Set<UIPress> = []
    private var repeatTask: Task<Void, Never>?

    override var canBecomeFirstResponder: Bool { true }

    /// UIKit can deliver Escape only as a key command, not to `pressesBegan`, so this view offers
    /// one; it is first in the responder chain. Not verified: on the simulator, XCTest's Escape
    /// reaches neither this command nor SwiftUI's "Close" shortcut.
    override var keyCommands: [UIKeyCommand]? {
        guard isActive else {
            return nil
        }
        let escape = UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(escapePressed))
        escape.wantsPriorityOverSystemBehavior = true
        return [escape]
    }

    @objc private func escapePressed() {
        _ = handle(KeyInput(special: .escape), false)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        updateFirstResponder()
    }

    private func updateFirstResponder() {
        if isActive, window != nil {
            if !isFirstResponder {
                becomeFirstResponder()
            }
        } else {
            stopRepeating()
            if isFirstResponder {
                resignFirstResponder()
            }
        }
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var unused = Set<UIPress>()
        for press in presses {
            if isActive, let key = press.key, handle(KeyInput(key), false) {
                usedPresses.insert(press)
                startRepeating(KeyInput(key))
            } else {
                unused.insert(press)
            }
        }
        if !unused.isEmpty {
            super.pressesBegan(unused, with: event)
        }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        finish(presses, with: event) { super.pressesEnded($0, with: $1) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        finish(presses, with: event) { super.pressesCancelled($0, with: $1) }
    }

    private func finish(_ presses: Set<UIPress>, with event: UIPressesEvent?, passOn: (Set<UIPress>, UIPressesEvent?) -> Void) {
        let used = presses.intersection(usedPresses)
        if !used.isEmpty {
            usedPresses.subtract(used)
            stopRepeating()
        }
        let unused = presses.subtracting(used)
        if !unused.isEmpty {
            passOn(unused, event)
        }
    }

    /// UIKit sends no repeats for a held key, so the view repeats it itself until the key is
    /// released. `handle` returns false for keys that do not repeat, which ends the loop.
    private func startRepeating(_ input: KeyInput) {
        stopRepeating()
        repeatTask = Task { [weak self] in
            try? await Task.sleep(for: Self.repeatDelay)
            while !Task.isCancelled {
                guard let self, self.isActive, self.handle(input, true) else {
                    return
                }
                try? await Task.sleep(for: Self.repeatInterval)
            }
        }
    }

    private func stopRepeating() {
        repeatTask?.cancel()
        repeatTask = nil
    }
}
#endif
