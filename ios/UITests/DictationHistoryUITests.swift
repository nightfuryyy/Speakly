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
        answer.typeText("?!")
        XCTAssertEqual(answer.value as? String, "?!")
        let check = app.buttons["media.dictation.check"].firstMatch
        FixtureUI.reach(check, in: app)
        XCTAssertFalse(check.isEnabled)
        XCTAssertFalse(app.staticTexts["media.dictation.score"].exists)

        FixtureUI.tap(answer, in: app, towardEnd: false)
        answer.typeText(" Synthetic word")
        FixtureUI.tap(check, in: app)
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
        FixtureUI.reach(check, in: app)
        XCTAssertFalse(check.isEnabled)
    }

    func testMissedWordCardStartsFromReferenceAndRequiresMeaning() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en"]
        app.launch()
        openDictation(in: app)

        func element(_ id: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: id).firstMatch
        }

        let answer = element("media.dictation.answer")
        FixtureUI.tap(answer, in: app)
        answer.typeText("can I do for you well would you mind if I sat down synthetic")
        FixtureUI.tap(app.buttons["media.dictation.check"], in: app)
        FixtureUI.tap(app.buttons["media.dictation.missedCards"].firstMatch, in: app)
        XCTAssertFalse(app.buttons["media.dictation.card.synthetic"].exists)
        FixtureUI.tap(app.buttons["media.dictation.card.What"], in: app)

        let front = element("card.front")
        FixtureUI.reach(front, in: app)
        XCTAssertEqual(front.value as? String, "What")
        XCTAssertEqual(element("card.example").value as? String, "What can I do for you?")
        let save = app.buttons["card.save"]
        XCTAssertFalse(save.isEnabled)
        let back = element("card.back")
        FixtureUI.tap(back, in: app)
        back.typeText("Gi")
        FixtureUI.tap(save, in: app)
        FixtureUI.wait(save, until: NSPredicate(format: "exists == false"))
    }
}
