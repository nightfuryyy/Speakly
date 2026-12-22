#if targetEnvironment(simulator)
import Foundation
import XCTest

/// C21 flows use the actual editor, Studio validators and exercise controls,
/// with a synthetic provider and a playback fixture that never touches audio hardware.
@MainActor
final class GeneratedAudioStudioTests: XCTestCase {
    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-mockStudio", "-mockStudioAudio",
                               "-fixtureRun", UUID().uuidString, "-speakly.locale", "en"]
        app.launch()
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 12))
        return app
    }

    private func tap(_ id: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.tap(app.buttons[id].firstMatch, in: app, file: file, line: line)
    }

    private func textInput(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func draft(_ prompt: String, type: String, in app: XCUIApplication) {
        tap("assistant.open", in: app)
        let field = textInput("assistant.question", in: app)
        FixtureUI.tap(field, in: app)
        field.typeText(prompt)
        tap("assistant.ask", in: app)
        let summary = app.staticTexts["assistant.draft.summary"].firstMatch
        FixtureUI.reach(summary, in: app)
        XCTAssertTrue(summary.label.contains(type + " · B1"))
        tap("assistant.openDraft", in: app)
        FixtureUI.reach(app.buttons["studio.generate"].firstMatch, in: app)
        XCTAssertFalse(app.buttons["studio.preview"].exists)
    }

    private func check(_ response: String, field: String, index: Int, in app: XCUIApplication) {
        let answer = textInput(field, in: app)
        FixtureUI.tap(answer, in: app)
        answer.typeText(response)
        tap("studio.text.check.\(index)", in: app)
    }

    func testC21GeneratedDictationValidatesThenChecksAndRevealsOneSentence() {
        let app = launch()
        draft("Create a dictation about a late train", type: "Dictation", in: app)
        tap("studio.generate", in: app)
        let status = app.staticTexts["studio.status"].firstMatch
        FixtureUI.wait(status, until: NSPredicate(format: "exists == true AND label CONTAINS %@", "incomplete or invalid"))
        XCTAssertFalse(app.buttons["studio.preview"].exists)
        XCTAssertFalse(app.buttons["studio.savedEntry"].exists)

        tap("studio.generate", in: app)
        let preview = app.buttons["studio.preview"].firstMatch
        FixtureUI.reach(preview, in: app)
        XCTAssertTrue(preview.label.contains("Fixture station dictation"))
        preview.tap()

        let title = app.navigationBars["Fixture station dictation"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        let reference = app.staticTexts["The train leaves at noon."].firstMatch
        XCTAssertFalse(reference.exists, "Dictation must not reveal its answer when opened.")
        let listen = app.buttons["studio.audio.dictation.0"].firstMatch
        FixtureUI.tap(listen, in: app)
        FixtureUI.wait(listen, until: NSPredicate(format: "exists == true AND label == 'Stop sentence 1'"))
        tap("studio.audio.stop", in: app)
        XCTAssertFalse(app.staticTexts["studio.audio.error"].exists)

        check("The train leaves at night", field: "studio.dictation.answer.0", index: 0, in: app)
        FixtureUI.reach(app.staticTexts["80% correct"].firstMatch, in: app)
        FixtureUI.reach(app.staticTexts["night → noon"].firstMatch, in: app)
        XCTAssertFalse(reference.exists, "Scoring one word should not open the complete reference.")
        let reveal = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "Reveal sentence 1")
        ).firstMatch
        FixtureUI.tap(reveal, in: app)
        FixtureUI.reach(reference, in: app)
        let otherReference = app.staticTexts["We waited beside the station clock."].firstMatch
        XCTAssertFalse(otherReference.exists)
        check("We waited beside the station clock", field: "studio.dictation.answer.1", index: 1, in: app)
        FixtureUI.reach(app.staticTexts["100% correct"].firstMatch, in: app)
        XCTAssertFalse(otherReference.exists, "Checking the second sentence does not reveal it.")
    }

    func testC21GeneratedSongStopsBackerAndShowsRecoverablePlaybackError() {
        let app = launch()
        draft("Create a song about commuting home", type: "Practice song", in: app)
        tap("studio.generate", in: app)
        let preview = app.buttons["studio.preview"].firstMatch
        FixtureUI.reach(preview, in: app)
        XCTAssertTrue(preview.label.contains("Fixture commute song"))
        preview.tap()

        let backing = app.buttons["studio.audio.song.backing"].firstMatch
        let stop = app.buttons["studio.audio.stop"].firstMatch
        let error = app.staticTexts["studio.audio.error"].firstMatch
        FixtureUI.tap(backing, in: app)
        // Let one backing finish normally: the renderer must accept the exact MIDI
        // rows and sample/byte count before the fixture returns without an error.
        FixtureUI.wait(stop, until: NSPredicate(format: "exists == true"))
        // Rendering plus four seconds of playback can outlast the default wait on a loaded runner.
        FixtureUI.wait(backing, until: NSPredicate(format: "exists == true AND label == 'Play instrumental backing'"),
                       timeout: 25)
        XCTAssertFalse(error.exists)

        FixtureUI.tap(backing, in: app)
        FixtureUI.reach(stop, in: app)
        app.swipeUp() // Scroll away from the song heading; the fixed Stop must still work.
        XCTAssertTrue(stop.isHittable)
        stop.tap()
        FixtureUI.wait(stop, until: NSPredicate(format: "exists == false"))
        XCTAssertFalse(error.exists)

        let lyric = app.buttons["studio.audio.song.lyric.0"].firstMatch
        FixtureUI.tap(lyric, in: app, towardEnd: false)
        FixtureUI.wait(error, until: NSPredicate(format: "exists == true AND label CONTAINS %@", "Could not play lyrics on line 1"))
        FixtureUI.reach(lyric, in: app)
        XCTAssertEqual(lyric.label, "Retry lyrics on line 1")
        lyric.tap()
        FixtureUI.wait(lyric, until: NSPredicate(format: "exists == true AND label == 'Stop lyrics on line 1'"))
        FixtureUI.wait(lyric, until: NSPredicate(format: "exists == true AND label == 'Play lyrics on line 1'"),
                       timeout: 25)
        XCTAssertFalse(error.exists)

        XCTAssertFalse(app.staticTexts["Start the day at noon"].exists)
        check("day", field: "studio.song.answer.0", index: 0, in: app)
        FixtureUI.reach(app.staticTexts["100% correct"].firstMatch, in: app)
        let reveal = app.descendants(matching: .any).matching(
            NSPredicate(format: "label == %@", "Reveal lyric and translation on line 1")
        ).firstMatch
        FixtureUI.tap(reveal, in: app)
        FixtureUI.reach(app.staticTexts["Start the day at noon"].firstMatch, in: app)
        XCTAssertFalse(app.staticTexts["Take the bus with me"].exists)
    }
}
#endif
