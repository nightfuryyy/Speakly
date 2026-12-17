import XCTest

@MainActor
final class StudyTests: XCTestCase {
    private func launch(_ args: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString] + args
        app.launch()
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 10))
        return app
    }

    private func tap(_ id: String, in app: XCUIApplication) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: 5), id)
        for _ in 0..<3 where !button.isHittable { app.swipeUp() }
        XCTAssertTrue(button.isHittable, id)
        button.tap()
    }

    func testOfflineLoopAndResume() {
        let app = launch()
        let first = app.staticTexts["lesson.prompt"].label
        tap("audio.sample", in: app)
        XCTAssertTrue(app.buttons["audio.sample"].waitForExistence(timeout: 5))
        tap("audio.record", in: app)
        tap("audio.finish", in: app)
        tap("audio.replay", in: app)
        XCTAssertTrue(app.buttons["audio.sample"].waitForExistence(timeout: 5))
        tap("lesson.next", in: app)
        let next = app.staticTexts["lesson.prompt"].label
        XCTAssertNotEqual(next, first)
        XCTAssertFalse(app.buttons["audio.replay"].exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["lesson.prompt"].label, next)
    }

    func testDeniedMicLeavesStudyAvailable() {
        let app = launch(["-denyMic"])
        tap("audio.record", in: app)
        XCTAssertTrue(app.staticTexts["audio.issue"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["audio.issue"].label.contains("MIC_DENIED"))
        tap("audio.sample", in: app)
        XCTAssertTrue(app.buttons["audio.sample"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["lesson.next"].isEnabled)
    }

    // Device recognition is intentionally absent in TestAudio. Check the
    // recoverable state without requesting TCC permission or sending audio.
    func testLocalSpeechUnavailableKeepsTypingAndPlayback() {
        let app = launch()
        tap("audio.record", in: app)
        tap("audio.finish", in: app)
        tap("compare.section", in: app)
        tap("compare.transcribe", in: app)
        XCTAssertTrue(app.staticTexts["compare.notice"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["audio.replay"].exists)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "compare.draft").firstMatch.isEnabled)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    private func openTab(_ index: Int, app: XCUIApplication) {
        let tab = app.tabBars.buttons.element(boundBy: index)
        XCTAssertTrue(tab.waitForExistence(timeout: 8))
        tab.tap()
    }

    func testBookmarkReviewAndTransferEntry() {
        let app = launch()
        tap("sentence.save", in: app)
        openTab(2, app: app)
        tap("review.reveal", in: app)
        tap("review.grade.good", in: app)
        tap("review.transfer.open", in: app)
        XCTAssertTrue(app.buttons["review.transfer.import.study"].waitForExistence(timeout: 10))
    }

    func testPronunciationAndMediaOpenInTheLibrary() {
        let app = launch()
        openTab(1, app: app)
        tap("library.pronunciation", in: app)
        XCTAssertTrue(app.buttons["pronunciation.words"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap("library.media", in: app)
        XCTAssertTrue(app.buttons["media.dictation"].waitForExistence(timeout: 10))
    }

    func testSettingsProvideOptInReminderButNoInitialPrompt() {
        let app = launch()
        tap("settings.open", in: app)
        let reminder = app.switches["review.reminder.enabled"]
        for _ in 0..<3 where !reminder.exists { app.swipeUp() }
        XCTAssertTrue(reminder.waitForExistence(timeout: 5))
        XCTAssertEqual(reminder.value as? String, "0")
    }
}
