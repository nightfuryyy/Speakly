#if targetEnvironment(simulator)
import CoreGraphics
import Foundation
import XCTest

@MainActor
final class SecondaryWebHierarchyUITests: XCTestCase {
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "vi"] + extra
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

    private func openBookmarks(_ app: XCUIApplication) {
        let button = app.buttons["today.shortcuts.saved"].firstMatch
        let disclosure = app.buttons["today.shortcuts.disclosure"].firstMatch
        if disclosure.exists, !button.exists { FixtureUI.tap(disclosure, in: app, towardEnd: false) }
        FixtureUI.tap(button, in: app, towardEnd: false)
    }

    private func railContainsCenter(_ control: XCUIElement, viewport: CGRect) -> Bool {
        guard control.exists else { return false }
        let frame = control.frame
        return !frame.isEmpty && !frame.isInfinite && viewport.contains(CGPoint(x: frame.midX, y: frame.midY))
    }

    private func reachRailTarget(_ target: XCUIElement, rail: XCUIElement, in app: XCUIApplication,
                                 file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<8 {
            let screen = app.frame
            let viewport = rail.frame.intersection(screen)
            guard viewport.width >= 44, viewport.height >= 20, !viewport.isEmpty else { break }
            if railContainsCenter(target, viewport: viewport), target.isHittable { return }
            let targetFrame = target.exists ? target.frame : .null
            let backwards = !targetFrame.isEmpty && !targetFrame.isInfinite && targetFrame.midX < viewport.minX
            // UIKit may expose a scroll container's full content frame.
            // Start and finish inside the actually visible horizontal rail.
            func point(_ fraction: CGFloat) -> XCUICoordinate {
                let x = viewport.minX + fraction * viewport.width
                return app.coordinate(withNormalizedOffset: CGVector(
                    dx: (x - screen.minX) / screen.width,
                    dy: (viewport.midY - screen.minY) / screen.height))
            }
            let left = point(0.32), right = point(0.75)
            let start = backwards ? left : right
            let finish = backwards ? right : left
            start.press(forDuration: 0.05, thenDragTo: finish, withVelocity: .slow, thenHoldForDuration: 0.12)
        }
        let viewport = rail.frame.intersection(app.frame)
        XCTAssertTrue(railContainsCenter(target, viewport: viewport), "Category not visible in the horizontal rail",
                      file: file, line: line)
    }

    func testLibraryRailAndProgressUseWebOrderingAndRealLocalMetrics() {
        let app = launch()
        tab(1, in: app)
        let nav = ["library", "reading", "films", "songs", "dictation"].map { item("library.nav." + $0, in: app) }
        XCTAssertTrue(nav[0].waitForExistence(timeout: 8))
        let rail = item("library.nav.scroll", in: app)
        let scrolls = rail.exists
        var previous: CGRect?
        for target in nav {
            if scrolls {
                let alreadyVisible = railContainsCenter(target, viewport: rail.frame.intersection(app.frame))
                reachRailTarget(target, rail: rail, in: app)
                if !alreadyVisible { previous = nil } // A pan changed the screen coordinates.
            }
            FixtureUI.wait(target, until: NSPredicate(format: "exists == true AND enabled == true"))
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
                       "Kho chính luôn dùng bài có sẵn, kể cả khi mất mạng. Kho công khai mở riêng; chỉ tải khi bạn chọn.")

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
        // Read and reach both real actions, even when Dynamic Type stacks
        // them below the initial viewport rather than above the empty card.
        FixtureUI.reach(routine, in: app)
        XCTAssertEqual(routine.label, "Luyện 5 phút")
        XCTAssertGreaterThanOrEqual(routine.frame.width, 100)
        if !flashcards.exists || flashcards.frame.isEmpty { FixtureUI.reach(flashcards, in: app) }
        let left = routine.frame, right = flashcards.frame
        XCTAssertFalse(left.isEmpty || right.isEmpty)
        if left.maxX <= right.minX + 1 {
            XCTAssertLessThan(left.midX, right.midX)
            XCTAssertTrue(left.minY < right.maxY && right.minY < left.maxY, "Paired actions share a row")
        } else {
            XCTAssertLessThanOrEqual(left.maxY, right.minY + 1, "Stacked actions keep the same order")
        }
        FixtureUI.reach(flashcards, in: app)
        XCTAssertEqual(flashcards.label, "Ôn flashcard")
        XCTAssertGreaterThanOrEqual(flashcards.frame.width, 100)
        FixtureUI.tap(flashcards, in: app)
        FixtureUI.wait(app.staticTexts["review.front"].firstMatch,
                       until: NSPredicate(format: "exists == true AND label == %@", first))
        FixtureUI.tap(app.buttons["review.sentences"].firstMatch, in: app, towardEnd: false)
        FixtureUI.read(empty, in: app)
        FixtureUI.tap(routine, in: app)
        let step = app.staticTexts["library.counter"].firstMatch
        FixtureUI.wait(step, until: NSPredicate(format: "exists == true AND label == %@", "Bước 1/4"))
        // On a clean launch there is no Library history, so this is a Library
        // push, not the sheet used to preserve an already-open Library drill.
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 1).isSelected)
        XCTAssertFalse(app.buttons["practice.shortcut.close"].exists)
        tab(2, in: app)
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

        openBookmarks(app)
        let row = app.buttons["bookmarks.open.0-1"].firstMatch
        FixtureUI.reach(row, in: app)
        XCTAssertTrue(row.label.contains(bookmarked))
        XCTAssertFalse(app.buttons["review.reveal"].exists)
        FixtureUI.tap(row, in: app)
        FixtureUI.wait(prompt, until: NSPredicate(format: "exists == true AND label == %@ AND value == 'committed'", bookmarked))
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 0).isSelected)

        openBookmarks(app)
        FixtureUI.tap(app.buttons["bookmarks.remove.0-1"].firstMatch, in: app)
        XCTAssertTrue(item("bookmarks.empty", in: app).waitForExistence(timeout: 8))
        XCTAssertFalse(row.exists)
        FixtureUI.tap(app.buttons["practice.shortcut.close"].firstMatch, in: app)
        XCTAssertEqual(prompt.label, bookmarked)
    }

    func testRecoveredBookmarksStayReadOnlyAndCanExport() {
        executionTimeAllowance = 240
        let app = launch(["-reviewFilesFixture", "-reviewFixtureRecoveredBookmarks"])
        openBookmarks(app)
        let warning = app.staticTexts["bookmarks.recovery.notice"].firstMatch
        let open = app.buttons["bookmarks.open.0-1"].firstMatch
        let remove = app.buttons["bookmarks.remove.0-1"].firstMatch
        func verifyReadOnly() {
            FixtureUI.read(warning, in: app, towardEnd: false)
            FixtureUI.reach(open, in: app, towardEnd: true)
            XCTAssertTrue(open.isEnabled)
            XCTAssertTrue(open.label.contains("What sizes do you have?"))
            FixtureUI.read(remove, in: app)
            XCTAssertFalse(remove.isEnabled, "An earlier snapshot must not become a new generation by removing a bookmark")
        }

        verifyReadOnly()
        remove.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        verifyReadOnly()

        // Opening the recovered bookmark must not re-enable edits by leaving the sheet.
        FixtureUI.tap(open, in: app)
        let prompt = app.staticTexts["lesson.prompt"].firstMatch
        FixtureUI.wait(prompt, until: NSPredicate(
            format: "exists == true AND label == %@ AND value == 'committed'", "What sizes do you have?"
        ))
        let todaySave = app.buttons["sentence.save"].firstMatch
        FixtureUI.read(todaySave, in: app, towardEnd: true)
        XCTAssertEqual(todaySave.label, "Bỏ lưu")
        XCTAssertFalse(todaySave.isEnabled, "The regular Today bookmark action is read-only too")
        todaySave.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        FixtureUI.tap(app.buttons["today.review.recovery"].firstMatch, in: app, towardEnd: false)
        verifyReadOnly()

        FixtureUI.tap(app.buttons["bookmarks.recovery.backup"].firstMatch, in: app, towardEnd: false)
        FixtureUI.tap(app.buttons["review.transfer.export.study"].firstMatch, in: app, towardEnd: true)
        XCTAssertFalse(app.buttons["practice.shortcut.close"].exists, "Backup has its own protected navigation")
        let fallbackNotice = app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@", "bản mới nhất không đọc được"
        )).firstMatch
        FixtureUI.read(fallbackNotice, in: app)
        FixtureUI.tap(app.buttons["review.transfer.save"].firstMatch, in: app)
        let summary = app.staticTexts["review.fixture.export.summary"].firstMatch
        XCTAssertTrue(summary.waitForExistence(timeout: 8))
        XCTAssertEqual(summary.label, "stars=0-1 rate=- profile=excluded")
        FixtureUI.tap(app.buttons["review.fixture.export.save"].firstMatch, in: app)
        FixtureUI.wait(app.staticTexts["review.transfer.status"].firstMatch,
                       until: NSPredicate(format: "exists == true AND label == %@", "Đã lưu tệp."))
        FixtureUI.tap(app.navigationBars.buttons.element(boundBy: 0), in: app)
        verifyReadOnly() // Export does not repair or replace the local snapshot.
        FixtureUI.tap(app.buttons["practice.shortcut.close"].firstMatch, in: app)

        app.terminate()
        app.launch() // Same fixture UUID; the seed never rewrites an existing snapshot directory.
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 12))
        openBookmarks(app)
        verifyReadOnly()
    }
}
#endif
