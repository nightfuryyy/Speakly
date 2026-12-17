#if targetEnvironment(simulator)
import Foundation
import XCTest

/// Exercises the same settings reducers and speech button as a learner.
/// No API keys, Keychain entries or network requests.
@MainActor
final class VoiceConsentUITests: XCTestCase {
    private func tap(_ name: String, in app: XCUIApplication,
                     file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.tap(app.buttons[name].firstMatch, in: app, file: file, line: line)
    }

    private func set(_ key: String, to expected: String, in app: XCUIApplication,
                     file: StaticString = #filePath, line: UInt = #line) {
        let control = app.switches[key].firstMatch
        FixtureUI.reach(control, in: app, file: file, line: line)
        XCTAssertNotEqual(control.value as? String, expected, file: file, line: line)
        let nested = control.switches.firstMatch
        if nested.exists && nested.isHittable { nested.tap() } else { control.tap() }
        FixtureUI.wait(control, until: NSPredicate(format: "value == %@", expected), file: file, line: line)
    }

    func testTextRecordingAndVoiceConsentAreDistinctAndVoiceCanStop() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en",
                               "-mockStudio", "-exerciseVoiceControls"]
        app.launch()
        FixtureUI.reach(app.staticTexts["lesson.prompt"].firstMatch, in: app)
        tap("settings.open", in: app)
        tap("settings.ai", in: app)
        let text = app.switches["ai.textFallback"].firstMatch
        let recording = app.switches["ai.recordingFallback"].firstMatch
        let voice = app.switches["ai.voice.consent"].firstMatch
        set("ai.textFallback", to: "1", in: app)
        FixtureUI.reach(recording, in: app)
        XCTAssertEqual(recording.value as? String, "0")
        set("ai.recordingFallback", to: "1", in: app)
        set("ai.textFallback", to: "0", in: app)
        FixtureUI.reach(recording, in: app)
        XCTAssertEqual(recording.value as? String, "1")
        FixtureUI.reach(voice, in: app)
        let play = app.buttons["ai.voice.play"].firstMatch
        let stop = app.buttons["ai.voice.stop"].firstMatch
        XCTAssertEqual(voice.value as? String, "0")
        XCTAssertFalse(play.exists)
        set("ai.voice.consent", to: "1", in: app)
        FixtureUI.reach(play, in: app)
        XCTAssertTrue(play.label.contains("Gemini"))
        XCTAssertFalse(stop.exists)
        FixtureUI.tap(play, in: app)
        FixtureUI.tap(stop, in: app)
        FixtureUI.wait(stop, until: NSPredicate(format: "exists == false"))
        let restored = app.buttons.matching(NSPredicate(
            format: "identifier == 'ai.voice.play' AND label CONTAINS 'Gemini'"
        )).firstMatch
        FixtureUI.reach(restored, in: app)
        XCTAssertTrue(restored.isEnabled)
        set("ai.voice.consent", to: "0", in: app)
        FixtureUI.wait(play, until: NSPredicate(format: "exists == false"))
        FixtureUI.reach(text, in: app)
        XCTAssertEqual(text.value as? String, "0")
        set("ai.recordingFallback", to: "0", in: app)
        tap("ai.list", in: app)
        let notice = app.staticTexts["ai.notice"].firstMatch
        FixtureUI.read(notice, in: app)
        XCTAssertEqual(notice.label, "2 compatible models.")
        tap("ai.probe", in: app)
        FixtureUI.wait(notice, until: NSPredicate(format: "exists == true AND label CONTAINS 'Rate limit'"))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
#endif
