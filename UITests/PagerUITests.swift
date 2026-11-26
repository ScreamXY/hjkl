import XCTest

/// The pagers and their page indicators: story pages and comment replies follow swipes, the keys
/// continue from a swiped page, a story keeps its page, and a rotation keeps the page on screen.
/// The app runs offline with the data in `Fixtures/`, so every run sees the same stories.
///
/// Run with `scripts/ui-test.sh` (iPhone and iPad simulators). Not part of CI.
@MainActor
final class PagerUITests: XCTestCase {
    private var app: XCUIApplication!

    func testStoryPagesFollowSwipes() throws {
        try launch(readyWhen: .firstStoryHasArticle)
        expectPage(1)
        for page in 2...5 {
            app.swipeLeft()
            expectPage(page)
        }
        app.swipeRight()
        expectPage(4)

        app.swipeUp()
        expect(story: 2)
        expectPage(1)
        app.swipeDown()
        expect(story: 1)
        expectPage(4, "a story keeps its page")
    }

    func testStartPageFromLaunchArguments() throws {
        try launch("-hjkl.story", "1", "-hjkl.page", "2", readyWhen: .storyShown)
        expect(story: 2)
        expectPage(3)
    }

    func testCommentRepliesFollowSwipes() throws {
        try launch("-hjkl.comments", "YES", readyWhen: .commentsShown)
        expect(thread: 1)
        expectReply(1)
        app.swipeLeft()
        expectReply(2)
        app.swipeLeft()
        expectReply(3)

        app.swipeUp()
        expect(thread: 2)
        app.swipeDown()
        expect(thread: 1)
        expectReply(3, "a thread keeps its page")
    }

    func testKeysContinueFromSwipedPage() throws {
        try connectHardwareKeyboard()
        try launch(readyWhen: .firstStoryHasArticle)
        app.swipeLeft()
        expectPage(2)
        app.swipeLeft()
        expectPage(3)
        app.typeKey(.rightArrow, modifierFlags: [])
        expectPage(4)
        app.typeKey("h", modifierFlags: [])
        expectPage(3)
        app.typeKey("j", modifierFlags: [])
        expect(story: 2)
    }

    func testRotationKeepsPage() throws {
        try launch(readyWhen: .firstStoryHasArticle)
        app.swipeLeft()
        expectPage(2)
        app.swipeLeft()
        expectPage(3)

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        expectPage(3, "after turning to landscape")
        // The next swipe proves the scroll view really shows page 3, not only the indicator.
        app.swipeLeft()
        expectPage(4)

        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        expectPage(4, "after turning back to portrait")
        app.swipeRight()
        expectPage(3)
    }

    // MARK: Helpers

    private enum Ready {
        /// Story 1 with its article. While reader mode loads the article, the story has 3 pages
        /// (cover, "loading", comments); with it, at least 5 on every simulator.
        case firstStoryHasArticle
        case storyShown
        case commentsShown
    }

    /// Starts the app offline on the Top feed.
    private func launch(_ arguments: String..., readyWhen ready: Ready) throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        app = XCUIApplication()
        app.launchArguments = ["-hjkl.feed", "top", "-skipSeenStories", "NO", "-showsSummaries", "NO"] + arguments
        app.launchEnvironment["HJKL_FIXTURES"] = try OfflineData.environmentValue()
        app.launch()
        switch ready {
        case .firstStoryHasArticle:
            wait("story 1 with its article") {
                self.shownLabel("feed-position") == "1 / 3" && (self.pageCount(of: "page-indicator") ?? 0) >= 5
            }
        case .storyShown:
            wait("a story") { self.shownLabel("page-indicator") != nil }
        case .commentsShown:
            wait("the comments") { self.shownLabel("thread-position") != nil }
        }
    }

    /// After a fresh boot, the simulator turns on hardware-keyboard mode only at the first key
    /// event. An app that is already running then never gets keyboard focus, and every key is
    /// lost (the next launch works). So: one launch with one key press, then the real launch.
    /// "x" has no binding in the app.
    private func connectHardwareKeyboard() throws {
        try launch(readyWhen: .storyShown)
        app.typeKey("x", modifierFlags: [])
        app.terminate()
    }

    private func expectPage(_ number: Int, _ note: String = "", file: StaticString = #filePath, line: UInt = #line) {
        expectLabel("page-indicator", startingWith: "Page \(number) of ", note, file: file, line: line)
    }

    private func expectReply(_ number: Int, _ note: String = "", file: StaticString = #filePath, line: UInt = #line) {
        expectLabel("reply-indicator", startingWith: "Page \(number) of ", note, file: file, line: line)
    }

    private func expect(story number: Int, file: StaticString = #filePath, line: UInt = #line) {
        expectLabel("feed-position", startingWith: "\(number) / 3", file: file, line: line)
    }

    private func expect(thread number: Int, file: StaticString = #filePath, line: UInt = #line) {
        expectLabel("thread-position", startingWith: "Thread \(number) of 2", file: file, line: line)
    }

    private func expectLabel(_ identifier: String, startingWith prefix: String, _ note: String = "", file: StaticString, line: UInt) {
        let found = poll { self.shownLabel(identifier)?.hasPrefix(prefix) == true }
        if !found {
            attachScreenshot(named: "\(identifier) not \(prefix)")
            XCTFail("\(identifier): expected \"\(prefix)…\", shown \"\(shownLabel(identifier) ?? "nothing")\". \(note)", file: file, line: line)
        }
    }

    /// The total in an indicator label like "Page 2 of 7".
    private func pageCount(of identifier: String) -> Int? {
        shownLabel(identifier)?.split(separator: " ").last.flatMap { Int($0) }
    }

    /// The label of the element with this identifier whose centre is on screen. Neighbouring
    /// stories have one too, but off screen. Reads a snapshot of the whole screen: unlike
    /// `isHittable`, a snapshot never fails the test while an element is moving.
    private func shownLabel(_ identifier: String) -> String? {
        guard let root = try? app.snapshot() else {
            return nil
        }
        let screen = root.frame
        return Self.elements(identifier, in: root)
            .first { !$0.frame.isEmpty && screen.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }?
            .label
    }

    private static func elements(_ identifier: String, in snapshot: any XCUIElementSnapshot) -> [any XCUIElementSnapshot] {
        (snapshot.identifier == identifier ? [snapshot] : []) + snapshot.children.flatMap { elements(identifier, in: $0) }
    }

    private func wait(_ what: String, file: StaticString = #filePath, line: UInt = #line, until condition: () -> Bool) {
        if !poll(timeout: 30, condition) {
            attachScreenshot(named: "timeout")
            XCTFail("Timed out waiting for \(what)", file: file, line: line)
        }
    }

    private func poll(timeout: TimeInterval = 10, _ condition: () -> Bool) -> Bool {
        let deadline = Date.now.addingTimeInterval(timeout)
        while !condition() {
            if Date.now > deadline {
                return false
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return true
    }

    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
