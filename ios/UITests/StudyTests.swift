import Foundation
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

    private func tap(_ id: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.tap(app.buttons[id].firstMatch, in: app, file: file, line: line)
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
        let prompt = app.staticTexts["lesson.prompt"]
        FixtureUI.wait(prompt, until: NSPredicate(format: "exists == true AND label != %@ AND value == 'committed'", first))
        let next = prompt.label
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
        FixtureUI.wait(app.buttons["lesson.next"], until: NSPredicate(format: "exists == true AND enabled == true"))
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
        let original = app.staticTexts["lesson.prompt"].label
        FixtureUI.bookmark(app)
        openTab(2, app: app)
        // The default segment grades a starter flashcard, not our bookmark.
        let segment = NSPredicate(format: "identifier == 'review.sentences' OR label == %@ OR label == %@",
                                  "Câu đã lưu", "Saved sentences")
        let saved = app.segmentedControls.buttons.matching(segment).firstMatch
        FixtureUI.tap(saved, in: app)
        let prompt = app.staticTexts["review.front"].firstMatch
        let answer = app.staticTexts["review.solution"].firstMatch
        let listen = app.buttons["review.listen"].firstMatch
        let grade = app.buttons["review.grade.good"].firstMatch
        let vietnamese = "Cho tôi một ly latte đá được không ạ?"
        FixtureUI.wait(prompt, until: NSPredicate(format: "exists == true AND label == %@", vietnamese))
        XCTAssertFalse(answer.exists, "Show only the Vietnamese prompt before reveal")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label == %@", original)).firstMatch.exists)
        XCTAssertFalse(listen.exists, "English audio would disclose the answer")
        XCTAssertFalse(grade.exists, "Grade only after comparing with the revealed English")
        let listed = app.buttons["review.collection.row.0-0"].firstMatch
        FixtureUI.reach(listed, in: app, towardEnd: true)
        XCTAssertEqual(listed.label, vietnamese, "The collapsed collection must not spoil the answer either")
        FixtureUI.tap(app.buttons["review.reveal"].firstMatch, in: app, towardEnd: false)
        FixtureUI.wait(answer, until: NSPredicate(format: "exists == true AND label == %@", original))
        FixtureUI.reach(listen, in: app)
        XCTAssertTrue(listen.isEnabled)
        FixtureUI.tap(grade, in: app)
        let done = app.staticTexts["review.caughtUp"]
        FixtureUI.read(done, in: app, towardEnd: false)
        XCTAssertFalse(answer.exists)
        XCTAssertFalse(listen.exists)
        XCTAssertTrue(["Bạn đã ôn hết lượt này.", "You’re all caught up."].contains(done.label))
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
        let reminder = app.switches["review.reminder.enabled"].firstMatch
        FixtureUI.reach(reminder, in: app)
        XCTAssertEqual(reminder.value as? String, "0")
    }
}
