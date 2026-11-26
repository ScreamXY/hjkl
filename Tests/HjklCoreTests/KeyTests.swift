import Foundation
import Testing
@testable import HjklCore

@Suite struct KeyInterpreterTests {
    private func key(_ characters: String, shift: Bool = false, command: Bool = false) -> KeyInput {
        KeyInput(characters: characters, shift: shift, hasCommandModifiers: command)
    }

    @Test func mapsArrowsPagingKeysAndVimKeys() {
        var keys = KeyInterpreter()
        #expect(keys.command(for: KeyInput(special: .down)) == .next)
        #expect(keys.command(for: KeyInput(special: .pageUp)) == .previous)
        #expect(keys.command(for: KeyInput(special: .space)) == .next)
        #expect(keys.command(for: KeyInput(special: .space, shift: true)) == .previous)
        #expect(keys.command(for: KeyInput(special: .right)) == .nextPage)
        #expect(keys.command(for: KeyInput(special: .home)) == .firstPage)
        #expect(keys.command(for: KeyInput(special: .end)) == .lastPage)
        #expect(keys.command(for: KeyInput(special: .escape)) == .close)
        #expect(keys.command(for: key("j")) == .next)
        #expect(keys.command(for: key("k")) == .previous)
        #expect(keys.command(for: key("l")) == .nextPage)
        #expect(keys.command(for: key("h")) == .previousPage)
        #expect(keys.command(for: key("0")) == .firstPage)
        #expect(keys.command(for: key("$", shift: true)) == .lastPage)
        #expect(keys.command(for: key("G", shift: true)) == .last)
        #expect(keys.command(for: key("c")) == .character("c"))
    }

    @Test func leavesShortcutsWithCommandKeysToTheSystem() {
        var keys = KeyInterpreter()
        #expect(keys.command(for: key("j", command: true)) == nil)
        #expect(keys.command(for: key("")) == nil)
    }

    @Test func doubleGJumpsToTheFirstItemOnlyWhenQuick() {
        var keys = KeyInterpreter()
        let start = Date(timeIntervalSince1970: 1_000)
        #expect(keys.command(for: key("g"), now: start) == .character("g"))
        #expect(keys.command(for: key("g"), now: start.addingTimeInterval(0.3)) == .first)
        // Slow: the second g starts a new "gg".
        #expect(keys.command(for: key("g"), now: start.addingTimeInterval(5)) == .character("g"))
        #expect(keys.command(for: key("g"), now: start.addingTimeInterval(6)) == .character("g"))
    }

    @Test func onlyStepsRepeatWhileAKeyIsHeld() {
        var keys = KeyInterpreter()
        #expect(keys.command(for: key("j"), isRepeat: true) == .next)
        #expect(keys.command(for: KeyInput(special: .left), isRepeat: true) == .previousPage)
        #expect(keys.command(for: key("s"), isRepeat: true) == nil)
        #expect(keys.command(for: KeyInput(special: .end), isRepeat: true) == nil)
        #expect(keys.command(for: KeyInput(special: .escape), isRepeat: true) == nil)
        #expect(keys.command(for: key("G", shift: true), isRepeat: true) == nil)
    }

    @Test func aHeldGDoesNotBecomeDoubleG() {
        var keys = KeyInterpreter()
        let start = Date(timeIntervalSince1970: 1_000)
        #expect(keys.command(for: key("g"), now: start) == .character("g"))
        #expect(keys.command(for: key("g"), isRepeat: true, now: start.addingTimeInterval(0.5)) == nil)
        #expect(keys.command(for: key("g"), isRepeat: true, now: start.addingTimeInterval(0.6)) == nil)
    }
}
