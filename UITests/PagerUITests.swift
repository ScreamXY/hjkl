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

    /// The article arrives while the reader is already on the last page. Its pages go in before
    /// that page, and the page on screen must stay the same one.
    func testPageStaysWhenTheArticleArrives() throws {
        try launch("-hjkl.readerDelay", "8", readyWhen: .storyShown)
        XCTAssertEqual(pageCount(of: "page-indicator"), 3, "cover, \"opening the article\", top comments")
        app.swipeLeft()
        expectPage(2)
        app.swipeLeft()
        expectPage(3)
        XCTAssertTrue(app.staticTexts["Top comments"].exists)

        wait("the article") { (self.pageCount(of: "page-indicator") ?? 0) >= 5 }
        let count = try XCTUnwrap(pageCount(of: "page-indicator"))
        expectPage(count, "still the top comments, now the last of \(count) pages")
        XCTAssertTrue(app.staticTexts["Top comments"].isHittable, "the top comments are still on screen")
        // The scroll view really shows the last page: one swipe back is the last article page.
        app.swipeRight()
        expectPage(count - 1)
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

    /// Also the first launch after a simulator boot: iPadOS turns on hardware-keyboard mode only
    /// at the first key event, and SwiftUI focus never reached an app that was already running.
    /// The keys now come through UIKit's responder chain (`pagerKeys`), so they must work here.
    func testKeysContinueFromSwipedPage() throws {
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

    /// Before the keys came through UIKit, no key worked in the comments on the simulator.
    /// Escape and Return are not tested: XCTest's synthesized Escape and Return reach the app
    /// but never its handlers or SwiftUI's shortcuts on the simulator, with or without this code.
    func testKeysInCommentsThenFeedAgain() throws {
        try launch("-hjkl.comments", "YES", readyWhen: .commentsShown)
        expectReply(1)
        app.typeKey("l", modifierFlags: [])
        expectReply(2)
        app.typeKey(.downArrow, modifierFlags: [])
        expect(thread: 2)
        app.typeKey("k", modifierFlags: [])
        expect(thread: 1)
        expectReply(2, "a thread keeps its page")
        app.buttons["Close"].tap()
        expect(story: 1)
        // Back in the feed, the keys belong to the feed again.
        app.typeKey("j", modifierFlags: [])
        expect(story: 2)
    }

    /// A sheet takes the keys while it is open, and the feed gets them back when it closes.
    func testShortcutsSheetGivesTheKeysBack() throws {
        try launch(readyWhen: .storyShown)
        app.typeKey("?", modifierFlags: [.shift])
        let sheet = app.navigationBars["Keyboard"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 5), "? opens the keyboard shortcuts")
        // j belongs to the sheet now, not to the feed behind it (which is hidden from the test
        // while the sheet is open: checked after it closes).
        app.typeKey("j", modifierFlags: [])
        app.buttons["Done"].tap()
        XCTAssertTrue(poll { !sheet.exists }, "Done closes the sheet")
        expect(story: 1)
        app.typeKey("j", modifierFlags: [])
        expect(story: 2)
    }

    /// The keyboard button is only on iPad (regular width).
    func testShortcutsButtonOpensTheSheet() throws {
        try launch(readyWhen: .storyShown)
        let button = app.buttons["Keyboard shortcuts"]
        try XCTSkipUnless(button.exists, "No keyboard button on this device")
        button.tap()
        XCTAssertTrue(app.navigationBars["Keyboard"].waitForExistence(timeout: 5), "the button opens the keyboard shortcuts")
    }

    /// The "all caught up" page says whether the feed has stories the reader has not seen. All
    /// three stories of the offline Top feed are on screen, so there is nothing new.
    func testCaughtUpPageSaysWhetherThereIsAnythingNew() throws {
        try launch(readyWhen: .storyShown)
        for _ in 1...3 {
            app.typeKey("j", modifierFlags: [])
        }
        XCTAssertTrue(app.staticTexts["You're all caught up"].waitForExistence(timeout: 5))
        expectLabel("new-story-check", startingWith: "Nothing new in the first 30 of Top", file: #filePath, line: #line)
    }

    /// With the largest text the bars ran off the screen, and "Open website" was cut off.
    func testBarsStayOnScreenWithTheLargestText() throws {
        try launch("-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", readyWhen: .storyShown)
        let screen = app.windows.firstMatch.frame
        for name in ["Save", "Open website", "Settings", "Refresh"] {
            let frame = app.buttons[name].firstMatch.frame
            XCTAssertTrue(screen.contains(frame), "\(name) is cut off: \(frame) in \(screen)")
        }
    }

    /// The header of a comment folds it and says so, also for VoiceOver.
    func testCommentsListFoldsAComment() throws {
        try launch("-hjkl.comments", "YES", "-commentsLayout", "list", readyWhen: .commentsListShown)
        let reply = app.staticTexts["Same here. Today my hands still go to j and k in every app."]
        XCTAssertTrue(reply.exists, "the reply is in the list")
        let header = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "fixture_dave")).firstMatch
        XCTAssertEqual(header.value as? String, "Level 1, expanded")
        header.tap()
        XCTAssertTrue(poll { !reply.exists }, "folding the comment hides its replies")
        XCTAssertEqual(header.value as? String, "Level 1, collapsed")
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
        case commentsListShown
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
                self.shownLabel("feed-position") == "1 of 3" && (self.pageCount(of: "page-indicator") ?? 0) >= 5
            }
        case .storyShown:
            wait("a story") { self.shownLabel("page-indicator") != nil }
        case .commentsShown:
            wait("the comments") { self.shownLabel("thread-position") != nil }
        case .commentsListShown:
            wait("the list of comments") { self.app.buttons["Next thread"].exists }
        }
    }

    private func expectPage(_ number: Int, _ note: String = "", file: StaticString = #filePath, line: UInt = #line) {
        expectLabel("page-indicator", startingWith: "Page \(number) of ", note, file: file, line: line)
    }

    private func expectReply(_ number: Int, _ note: String = "", file: StaticString = #filePath, line: UInt = #line) {
        expectLabel("reply-indicator", startingWith: "Page \(number) of ", note, file: file, line: line)
    }

    private func expect(story number: Int, file: StaticString = #filePath, line: UInt = #line) {
        expectLabel("feed-position", startingWith: "\(number) of 3", file: file, line: line)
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
