import Foundation
import XCTest

@MainActor
final class DictationHistoryUITests: XCTestCase {
    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en"]
        app.launch()
        openDictation(in: app)
        return app
    }

    private func openDictation(in app: XCUIApplication) {
        let library = app.tabBars.buttons.element(boundBy: 1)
        FixtureUI.tap(library, in: app)
        FixtureUI.tap(app.buttons["library.media"].firstMatch, in: app)
        FixtureUI.tap(app.buttons["media.dictation"].firstMatch, in: app)
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func gradeFromKeyboard(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        // Never scroll a table while looking for the accessory button: a drag can resign focus.
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 8), file: file, line: line)
        let grade = app.buttons["media.dictation.keyboardCheck"].firstMatch
        FixtureUI.wait(grade, until: NSPredicate(format: "exists == true AND enabled == true AND hittable == true"), file: file, line: line)
        grade.tap()
        FixtureUI.wait(app.keyboards.firstMatch, until: NSPredicate(format: "exists == false"), file: file, line: line)
    }

    func testBundledDictationRestoresScoreButNeverRestoresDraft() {
        // Two launches plus typed input; slow shared runners exceeded the 180 s default.
        executionTimeAllowance = 240
        let app = launch()
        let answer = element("media.dictation.answer", in: app)
        FixtureUI.tap(answer, in: app)
        answer.typeText("?!")
        XCTAssertEqual(answer.value as? String, "?!")
        let keyboardCheck = app.buttons["media.dictation.keyboardCheck"].firstMatch
        FixtureUI.wait(keyboardCheck, until: NSPredicate(format: "exists == true AND enabled == false"))
        XCTAssertFalse(app.staticTexts["media.dictation.score"].exists)

        answer.typeText(" What can I do for you? Synthetic word")
        gradeFromKeyboard(in: app)
        let score = app.staticTexts["media.dictation.score"].firstMatch
        FixtureUI.read(score, in: app)
        XCTAssertEqual(score.label, "Text match: 43%")
        XCTAssertFalse(answer.exists, "A submitted answer is read-only until Edit is chosen")
        let history = app.staticTexts["media.dictation.history"].firstMatch
        FixtureUI.read(history, in: app)
        FixtureUI.wait(history, until: NSPredicate(format: "exists == true AND label == %@", "Average 43% · 1 attempt"))

        FixtureUI.tap(app.buttons["media.dictation.editAnswer"].firstMatch, in: app)
        FixtureUI.reach(answer, in: app, towardEnd: false)
        XCTAssertTrue((answer.value as? String ?? "").contains("Synthetic word"))
        XCTAssertFalse(score.exists)
        app.terminate()
        app.launch()
        openDictation(in: app)
        FixtureUI.read(history, in: app)
        FixtureUI.wait(history, until: NSPredicate(format: "exists == true AND label == %@", "Average 43% · 1 attempt"))
        XCTAssertFalse(score.exists, "Only history is durable, not the graded turn")
        FixtureUI.reach(answer, in: app, towardEnd: false)
        XCTAssertFalse((answer.value as? String ?? "").contains("Synthetic word"))
        let check = app.buttons["media.dictation.check"].firstMatch
        FixtureUI.reach(check, in: app)
        XCTAssertFalse(check.isEnabled)
    }

    func testMissedWordCardStartsFromReferenceAndRequiresMeaning() {
        let app = launch()
        let answer = element("media.dictation.answer", in: app)
        FixtureUI.tap(answer, in: app)
        answer.typeText("can I do for you well would you mind if I sat down synthetic")
        gradeFromKeyboard(in: app)
        let score = app.staticTexts["media.dictation.score"].firstMatch
        FixtureUI.read(score, in: app)
        XCTAssertEqual(score.label, "Text match: 86%")

        FixtureUI.tap(app.buttons["media.dictation.missedCards"].firstMatch, in: app)
        XCTAssertFalse(app.buttons["media.dictation.card.synthetic"].exists)
        FixtureUI.tap(app.buttons["media.dictation.card.What"].firstMatch, in: app)

        let front = element("card.front", in: app)
        FixtureUI.reach(front, in: app)
        XCTAssertEqual(front.value as? String, "What")
        XCTAssertEqual(element("card.example", in: app).value as? String, "What can I do for you?")
        let save = app.buttons["card.save"].firstMatch
        XCTAssertFalse(save.isEnabled)
        let back = element("card.back", in: app)
        FixtureUI.tap(back, in: app)
        back.typeText("Gi")
        FixtureUI.tap(save, in: app)
        FixtureUI.wait(save, until: NSPredicate(format: "exists == false"))
    }
}
