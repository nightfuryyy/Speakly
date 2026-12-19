#if targetEnvironment(simulator)
import CoreGraphics
import Foundation
import XCTest

@MainActor
final class SecondaryWebHierarchyUITests: XCTestCase {
    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "vi"]
        app.launch()
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 12))
        return app
    }

    private func tab(_ index: Int, in app: XCUIApplication) {
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: index), in: app)
    }

    private func item(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    func testLibraryRailAndProgressUseWebOrderingAndRealLocalMetrics() {
        let app = launch()
        tab(1, in: app)
        FixtureUI.wait(item("library.nav.films", in: app),
                       until: NSPredicate(format: "exists == true AND enabled == true"))
        let nav = ["library", "reading", "films", "songs", "dictation"].map { item("library.nav." + $0, in: app) }
        var previous: CGRect?
        for target in nav {
            XCTAssertTrue(target.exists)
            XCTAssertTrue(target.isHittable)
            XCTAssertGreaterThanOrEqual(target.frame.width, 43.5)
            if let previous { XCTAssertLessThanOrEqual(previous.maxX, target.frame.minX + 1) }
            previous = target.frame
        }
        let builtIn = item("library.home.bundled", in: app)
        let server = item("library.public", in: app)
        FixtureUI.reach(server, in: app)
        XCTAssertLessThan(builtIn.frame.midY, server.frame.midY)
        XCTAssertEqual(item("library.home.sourceStatus", in: app).label,
                       "Dùng bài đi kèm ứng dụng. Tiến độ vẫn lưu trên thiết bị.")

        tab(3, in: app)
        let metrics = [
            ("streak", "Ngày liên tiếp", "0"),
            ("recordings", "Lượt ghi âm", "0"),
            ("sentences", "Câu đã luyện", "0/176"),
        ]
        for (id, label, value) in metrics {
            let metric = item("progress.metric." + id, in: app)
            FixtureUI.read(metric, in: app)
            XCTAssertEqual(metric.label, label)
            XCTAssertEqual(metric.value as? String, value)
        }
        let cafe = app.buttons["progress.topic.0-0"].firstMatch
        FixtureUI.reach(cafe, in: app)
        XCTAssertEqual(cafe.value as? String, "0/8 câu")
    }

    func testReviewStartsWithSavedSentencesAndOpensActualPracticeActions() {
        let app = launch()
        let prompt = app.staticTexts["lesson.prompt"].firstMatch
        let first = prompt.label
        tab(2, in: app)
        let empty = app.staticTexts["review.empty"].firstMatch
        FixtureUI.read(empty, in: app)
        XCTAssertEqual(empty.label, "Chưa có câu nào được lưu")
        XCTAssertFalse(app.staticTexts["review.front"].exists, "Never show a starter card in saved sentences")
        let flashcards = app.buttons["review.startFlashcards"].firstMatch
        let routine = app.buttons["review.openRoutine"].firstMatch
        FixtureUI.reach(routine, in: app, towardEnd: false)
        XCTAssertLessThan(routine.frame.midX, flashcards.frame.midX)
        FixtureUI.tap(flashcards, in: app, towardEnd: false)
        FixtureUI.wait(app.staticTexts["review.front"].firstMatch,
                       until: NSPredicate(format: "exists == true AND label == %@", first))
        FixtureUI.tap(app.buttons["review.sentences"].firstMatch, in: app, towardEnd: false)
        FixtureUI.read(empty, in: app)
        FixtureUI.tap(routine, in: app, towardEnd: false)
        let deck = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "library.deck.routine:")).firstMatch
        FixtureUI.reach(deck, in: app, towardEnd: true)
        FixtureUI.tap(app.buttons["practice.shortcut.close"].firstMatch, in: app)
        FixtureUI.tap(app.buttons["review.openPractice"].firstMatch, in: app, towardEnd: false)
        FixtureUI.wait(prompt, until: NSPredicate(format: "exists == true AND label == %@", first))
    }

    func testTodayBookmarkSheetOpensExactLineThenRemovesItWithoutOpeningReview() {
        let app = launch()
        let prompt = app.staticTexts["lesson.prompt"].firstMatch
        let next = app.buttons["lesson.next"].firstMatch
        let first = prompt.label
        FixtureUI.tap(next, in: app, towardEnd: true)
        FixtureUI.wait(prompt, until: NSPredicate(format: "exists == true AND label != %@ AND value == 'committed'", first))
        let bookmarked = prompt.label
        FixtureUI.bookmark(app)
        FixtureUI.tap(next, in: app, towardEnd: true)
        FixtureUI.wait(prompt, until: NSPredicate(format: "exists == true AND label != %@ AND value == 'committed'", bookmarked))

        func openBookmarks() {
            let button = app.buttons["today.shortcuts.saved"].firstMatch
            let disclosure = app.buttons["today.shortcuts.disclosure"].firstMatch
            if disclosure.exists, !button.exists { FixtureUI.tap(disclosure, in: app, towardEnd: false) }
            FixtureUI.tap(button, in: app, towardEnd: false)
        }

        openBookmarks()
        let row = app.buttons["bookmarks.open.0-1"].firstMatch
        FixtureUI.reach(row, in: app)
        XCTAssertTrue(row.label.contains(bookmarked))
        XCTAssertFalse(app.buttons["review.reveal"].exists)
        FixtureUI.tap(row, in: app)
        FixtureUI.wait(prompt, until: NSPredicate(format: "exists == true AND label == %@ AND value == 'committed'", bookmarked))
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 0).isSelected)

        openBookmarks()
        FixtureUI.tap(app.buttons["bookmarks.remove.0-1"].firstMatch, in: app)
        XCTAssertTrue(item("bookmarks.empty", in: app).waitForExistence(timeout: 8))
        XCTAssertFalse(row.exists)
        FixtureUI.tap(app.buttons["practice.shortcut.close"].firstMatch, in: app)
        XCTAssertEqual(prompt.label, bookmarked)
    }
}
#endif
