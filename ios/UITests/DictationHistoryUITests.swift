import Foundation
import XCTest

@MainActor
final class DictationHistoryUITests: XCTestCase {
    private func openDictation(in app: XCUIApplication) {
        let library = app.tabBars.buttons.element(boundBy: 1)
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        library.tap()
        FixtureUI.tap(app.buttons["library.media"], in: app)
        FixtureUI.tap(app.buttons["media.dictation"], in: app)
    }

    func testBundledDictationRestoresScoreButNeverRestoresDraft() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en"]
        app.launch()
        openDictation(in: app)

        let answer = app.descendants(matching: .any).matching(identifier: "media.dictation.answer").firstMatch
        FixtureUI.tap(answer, in: app)
        answer.typeText("Synthetic word")
        FixtureUI.tap(app.buttons["media.dictation.check"], in: app)
        let history = app.staticTexts["media.dictation.history"]
        FixtureUI.reach(history, in: app)
        XCTAssertTrue(history.label.hasSuffix("· 1 attempt"))

        app.terminate()
        app.launch()
        openDictation(in: app)
        FixtureUI.reach(history, in: app)
        XCTAssertTrue(history.label.hasSuffix("· 1 attempt"))
        FixtureUI.reach(answer, in: app)
        XCTAssertFalse((answer.value as? String ?? "").contains("Synthetic word"))
        let check = app.buttons["media.dictation.check"]
        FixtureUI.reach(check, in: app)
        XCTAssertFalse(check.isEnabled)
    }
}
