#if targetEnvironment(simulator)
import Foundation
import XCTest

/// Real forms, pinned public catalog and practice state, but a synthetic audio
/// adapter. Hearing the speaker and judging the voice are separate device checks.
@MainActor
final class PronunciationCoverageUITests: XCTestCase {
    private func launch(english: Bool = true, denyMic: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString,
                               "-speakly.locale", english ? "en" : "vi", "-exerciseSpeech"]
        if denyMic { app.launchArguments += ["-denyMic"] }
        app.launch()
        FixtureUI.reach(app.staticTexts["lesson.prompt"].firstMatch, in: app)
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 1), in: app)
        tap("library.pronunciation", in: app)
        return app
    }

    private func item(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(_ id: String, in app: XCUIApplication,
                     file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.tap(item(id, in: app), in: app, file: file, line: line)
    }

    func testSoundPairFailedListenKeepsQuizLockedThenNewPairResetsIt() {
        let app = launch(denyMic: true)
        tap("pronunciation.ipa", in: app)
        let choice = app.buttons["ipa.choice.0"].firstMatch
        FixtureUI.reach(choice, in: app)
        XCTAssertEqual(choice.label, "ship")
        XCTAssertFalse(choice.isEnabled)
        tap("ipa.listen", in: app)
        let error = app.staticTexts["pronunciation.error"].firstMatch
        FixtureUI.read(error, in: app)
        XCTAssertTrue(error.label.contains("unavailable"))
        XCTAssertFalse(choice.isEnabled)
        tap("ipa.listen", in: app)
        FixtureUI.wait(choice, until: NSPredicate(format: "exists == true AND enabled == true"))
        XCTAssertFalse(error.exists)
        FixtureUI.tap(choice, in: app)
        let result = app.staticTexts["ipa.result"].firstMatch
        FixtureUI.read(result, in: app)
        // A random target is correct pedagogically. Whichever was played, the
        // result must correspond to BOTH the chosen word and the true target.
        XCTAssertTrue(result.label.contains("Correct: ship") || result.label.contains("You heard: sheep"))
        XCTAssertFalse(choice.isEnabled)
        tap("ipa.next", in: app)
        FixtureUI.wait(choice, until: NSPredicate(format: "label == 'sit' AND enabled == false"))
        XCTAssertFalse(result.exists)
        tap("pronunciation.record", in: app)
        let denied = app.staticTexts.matching(NSPredicate(
            format: "identifier == 'pronunciation.error' AND label CONTAINS 'microphone'"
        )).firstMatch
        FixtureUI.read(denied, in: app)
        XCTAssertFalse(app.buttons["pronunciation.replay"].exists)
        FixtureUI.read(item("ipa.bridge", in: app), in: app)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    func testWordSearchUsesVietnameseCuesAndClearsTheTakeOnReset() {
        let app = launch(english: false)
        tap("pronunciation.words", in: app)
        let search = app.textFields["words.search"].firstMatch
        let word = app.staticTexts["words.word"].firstMatch
        FixtureUI.tap(search, in: app)
        search.typeText("zxqyzz\n")
        let empty = app.staticTexts["words.empty"].firstMatch
        FixtureUI.read(empty, in: app)
        XCTAssertEqual(empty.label, "Không có từ phù hợp")
        XCTAssertFalse(word.exists)
        tap("words.reset", in: app)
        FixtureUI.read(word, in: app)
        XCTAssertEqual(word.label, "restaurant")
        FixtureUI.tap(search, in: app)
        search.typeText("thu tu\n")
        FixtureUI.wait(word, until: NSPredicate(format: "exists == true AND label == 'Wednesday'"))
        XCTAssertEqual(app.staticTexts["words.ipa"].firstMatch.label, "/ˈwɛnz.deɪ/")
        tap("pronunciation.sample", in: app)
        let error = app.staticTexts["pronunciation.error"].firstMatch
        FixtureUI.read(error, in: app)
        tap("pronunciation.slow", in: app)
        FixtureUI.wait(error, until: NSPredicate(format: "exists == false"))
        tap("pronunciation.record", in: app)
        tap("pronunciation.finish", in: app)
        let replay = app.buttons["pronunciation.replay"].firstMatch
        FixtureUI.reach(replay, in: app)
        let reading = item("words.reading", in: app)
        FixtureUI.read(reading, in: app)
        XCTAssertTrue(reading.label.contains("WED-nes-đêi"))
        XCTAssertTrue(reading.label.contains("WENZ-đêi"))
        FixtureUI.tap(item("words.reset", in: app), in: app, towardEnd: false)
        FixtureUI.wait(word, until: NSPredicate(format: "exists == true AND label == 'restaurant'"))
        FixtureUI.reach(app.buttons["pronunciation.record"].firstMatch, in: app)
        XCTAssertFalse(replay.exists)
        XCTAssertFalse(error.exists)
    }

    func testEverySoundModeRevealsTheExactTargetAndClearsItOnAdvance() {
        let app = launch()
        let examples = [
            ("stress", "I need your answer before lunch.", "1", "1. /æn/", "Emphasis: answer."),
            ("endings", "Can I have some rice with my soup?", "1", "/s/", "Listen for the endings in: rice."),
            ("linking", "Pick it up before the dog does.", "1", "Pick‿it", "Link Pick to it."),
            ("rhythm", "Can I pay by card?", "1", "card", "Emphasis: card.")
        ]
        for (mode, phrase, picked, goal, cue) in examples {
            tap("pronunciation." + mode, in: app)
            let sentence = item("sounds.sentence", in: app)
            let result = item("sounds.feedback", in: app)
            let annotation = item("sounds.annotation", in: app)
            FixtureUI.read(sentence, in: app)
            XCTAssertEqual(sentence.label, phrase)
            XCTAssertFalse(annotation.exists)
            tap("sounds.choice." + picked, in: app)
            FixtureUI.read(result, in: app)
            let status = mode == "stress" || mode == "linking" ? "Compare the two" : "Correct"
            XCTAssertEqual(result.label, status + ". Target: " + goal)
            FixtureUI.read(annotation, in: app)
            XCTAssertEqual(annotation.label, cue)
            if mode == "linking" {
                tap("sounds.next", in: app)
                FixtureUI.read(sentence, in: app)
                XCTAssertNotEqual(sentence.label, phrase)
                XCTAssertFalse(result.exists)
                XCTAssertFalse(annotation.exists)
                let progress = item("sounds.progress", in: app)
                FixtureUI.read(progress, in: app)
                XCTAssertTrue(progress.label.contains("1/42"))
            }
            FixtureUI.tap(app.navigationBars.buttons.element(boundBy: 0), in: app)
        }
    }
}
#endif
