#if targetEnvironment(simulator)
import Foundation
import XCTest

/// Exercises the same settings reducers and speech button as a learner.
/// No API keys, Keychain entries or network requests.
@MainActor
final class VoiceConsentUITests: XCTestCase {
    private func tap(_ name: String, in app: XCUIApplication, towardEnd: Bool? = nil,
                     file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.tap(app.buttons[name].firstMatch, in: app, towardEnd: towardEnd, file: file, line: line)
    }

    func testTesterEntersOneCodeWithoutProviderKeyAndCanCancelBeforeActivation() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en", "-mockTesterEnrollment"]
        app.launch()
        FixtureUI.read(app.staticTexts["lesson.prompt"].firstMatch, in: app)
        tap("settings.open", in: app)
        tap("settings.ai", in: app)
        tap("ai.managedEnter", in: app)
        let confirm = app.buttons["ai.managedCodeActivate"].firstMatch
        FixtureUI.reach(confirm, in: app)
        XCTAssertFalse(confirm.isEnabled)
        tap("ai.managedCodeCancel", in: app)
        tap("ai.managedEnter", in: app)
        let field = app.secureTextFields["ai.managedCode"].firstMatch
        let hint = app.staticTexts["ai.managedCodeFormat"].firstMatch
        FixtureUI.tap(field, in: app)
        field.typeText("TESTER_KEY=XX")
        FixtureUI.wait(hint, until: NSPredicate(format: "exists == true AND label CONTAINS '2/43'"))
        field.typeText(String(repeating: "X", count: 41) + "\n")
        FixtureUI.read(hint, in: app)
        XCTAssertTrue(hint.label.contains("hasn’t verified"))
        FixtureUI.tap(confirm, in: app)
        let rejected = app.staticTexts["ai.managedCodeError"].firstMatch
        FixtureUI.read(rejected, in: app)
        XCTAssertTrue(rejected.label.contains("expired or already used"))
        XCTAssertTrue(field.exists)
        XCTAssertFalse(app.staticTexts["ai.managedCodeSuccess"].exists)
        tap("ai.managedCodeCancel", in: app)
        tap("ai.managedEnter", in: app)
        FixtureUI.tap(field, in: app)
        field.typeText("TESTER_KEY=" + String(repeating: "I", count: 43) + "\n")
        let fallback = app.switches["ai.managedCodeGroq"].firstMatch
        FixtureUI.reach(fallback, in: app)
        XCTAssertEqual(fallback.value as? String, "0")
        FixtureUI.tap(confirm, in: app)
        let success = app.staticTexts["ai.managedCodeSuccess"].firstMatch
        FixtureUI.read(success, in: app)
        XCTAssertTrue(success.label.contains("text AI is active"))
        XCTAssertFalse(confirm.exists)
        tap("ai.managedCodeDone", in: app)
        FixtureUI.read(app.staticTexts["ai.managedPersistent"].firstMatch, in: app)
        let managed = app.switches["ai.managedRoute"].firstMatch
        FixtureUI.reach(managed, in: app)
        XCTAssertEqual(managed.value as? String, "1")
        XCTAssertFalse(app.buttons["ai.managedEnter"].exists)
        XCTAssertFalse(app.switches["ai.voice.consent"].exists)
        FixtureUI.reach(app.buttons["ai.managedImport"].firstMatch, in: app)
    }

    func testC18ManagedTranscriptCoachingRequiresApprovalAndClearsOnEdit() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en",
                               "-mockTesterEnrollment", "-mockTranscriptCoach", "-mockRecording"]
        app.launch()
        let lesson = app.staticTexts["lesson.prompt"].firstMatch
        FixtureUI.read(lesson, in: app)
        tap("settings.open", in: app)
        tap("settings.ai", in: app)
        tap("ai.managedEnter", in: app)
        let code = app.secureTextFields["ai.managedCode"].firstMatch
        FixtureUI.tap(code, in: app)
        code.typeText("TESTER_KEY=" + String(repeating: "I", count: 43) + "\n")
        tap("ai.managedCodeActivate", in: app)
        tap("ai.managedCodeDone", in: app)
        let done = app.navigationBars.buttons["Done"].firstMatch
        if !done.isHittable { FixtureUI.tap(app.navigationBars.firstMatch.buttons.firstMatch, in: app) }
        FixtureUI.tap(done, in: app)
        FixtureUI.read(lesson, in: app)

        let preview = app.buttons["transcript.coach.preview"].firstMatch
        let send = app.buttons["transcript.coach.send"].firstMatch
        let result = app.staticTexts["transcript.coach.result"].firstMatch
        tap("audio.record", in: app)
        tap("audio.finish", in: app)
        XCTAssertFalse(preview.exists)
        XCTAssertFalse(app.buttons["recording.review"].exists)
        tap("compare.transcribe", in: app)
        let input = app.descendants(matching: .any).matching(identifier: "transcript.coach.input").firstMatch
        FixtureUI.tap(input, in: app)
        XCTAssertFalse(preview.isEnabled)
        input.typeText("A separate sentence.")
        FixtureUI.tap(preview, in: app)
        let draft = app.staticTexts["transcript.coach.draft"].firstMatch
        FixtureUI.read(draft, in: app)
        XCTAssertEqual(draft.label, "A separate sentence.")
        XCTAssertFalse(app.staticTexts["transcript.coach.reference"].exists)
        FixtureUI.read(app.staticTexts["Groq fallback is off."].firstMatch, in: app)
        XCTAssertFalse(result.exists)
        tap("transcript.coach.edit", in: app)
        FixtureUI.wait(send, until: NSPredicate(format: "exists == false"))
        XCTAssertFalse(result.exists)

        FixtureUI.tap(preview, in: app)
        FixtureUI.tap(send, in: app)
        FixtureUI.read(result, in: app)
        XCTAssertEqual(result.label, "Verified text-only coaching receipt.")
        tap("compare.clear", in: app, towardEnd: false)
        FixtureUI.wait(result, until: NSPredicate(format: "exists == false"))
        XCTAssertFalse(preview.exists)
    }

    func testExpiredBetaOffersExplicitPersonalTextOrForgetWithoutSending() {
        continueAfterFailure = false
        for hasPersonalKey in [true, false] {
            let app = XCUIApplication()
            app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en",
                                   "-mockStudio", "-mockExpiredManagedText"] + (hasPersonalKey ? [] : ["-mockStudioNoKey"])
            app.launch()
            FixtureUI.read(app.staticTexts["lesson.prompt"].firstMatch, in: app)
            tap("settings.open", in: app)
            tap("settings.ai", in: app)

            let unavailable = app.staticTexts["ai.managedUnavailable"].firstMatch
            let personal = app.buttons["ai.managedUsePersonal"].firstMatch
            let forget = app.buttons["ai.managedForget"].firstMatch
            FixtureUI.read(unavailable, in: app)
            FixtureUI.reach(personal, in: app)
            FixtureUI.reach(forget, in: app)
            FixtureUI.reach(app.buttons["ai.managedImport"].firstMatch, in: app)
            XCTAssertFalse(app.switches["ai.managedGroq"].exists)
            FixtureUI.tap(hasPersonalKey ? personal : forget, in: app, towardEnd: false)
            if !hasPersonalKey {
                // Forgetting access can need a new invitation, so it asks first.
                let alert = app.alerts.firstMatch
                XCTAssertTrue(alert.waitForExistence(timeout: 5))
                XCTAssertTrue(unavailable.exists, "Nothing changes before the learner confirms")
                alert.buttons.matching(NSPredicate(format: "identifier == 'ai.confirmDelete' OR label == 'Remove'")).firstMatch.tap()
            }

            FixtureUI.wait(unavailable, until: NSPredicate(format: "exists == false"))
            FixtureUI.reach(app.buttons["ai.managedImport"].firstMatch, in: app)
            XCTAssertFalse(personal.exists)
            XCTAssertFalse(forget.exists)
            // Without a key, personal settings open only when the learner chooses that route.
            if !hasPersonalKey { tap("ai.showPersonal", in: app, towardEnd: true) }
            let enabled = app.switches["ai.enabled"].firstMatch
            FixtureUI.reach(enabled, in: app, towardEnd: false)
            XCTAssertEqual(enabled.value as? String, hasPersonalKey ? "1" : "0")
            if hasPersonalKey { FixtureUI.reach(app.buttons["ai.remove.0"].firstMatch, in: app, towardEnd: true) }
            let unsent = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "0 requests to this provider")).firstMatch
            FixtureUI.read(unsent, in: app, towardEnd: true)
            app.terminate()
        }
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
        FixtureUI.setSwitch("ai.textFallback", on: true, in: app, towardEnd: true)
        FixtureUI.reach(recording, in: app, towardEnd: true)
        XCTAssertEqual(recording.value as? String, "0")
        FixtureUI.setSwitch("ai.recordingFallback", on: true, in: app, towardEnd: true)
        FixtureUI.setSwitch("ai.textFallback", on: false, in: app, towardEnd: false)
        FixtureUI.reach(recording, in: app, towardEnd: true)
        XCTAssertEqual(recording.value as? String, "1")
        FixtureUI.reach(voice, in: app, towardEnd: true)
        let play = app.buttons["ai.voice.play"].firstMatch
        let stop = app.buttons["ai.voice.stop"].firstMatch
        XCTAssertEqual(voice.value as? String, "0")
        XCTAssertFalse(play.exists)
        FixtureUI.setSwitch("ai.voice.consent", on: true, in: app, towardEnd: true)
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
        FixtureUI.setSwitch("ai.voice.consent", on: false, in: app, towardEnd: false)
        FixtureUI.wait(play, until: NSPredicate(format: "exists == false"))
        // Revoking voice removes the input, playback and voice picker. The
        // earlier text-permission switch is above us, outside the lazy Form.
        FixtureUI.reach(text, in: app, towardEnd: false)
        XCTAssertEqual(text.value as? String, "0")
        FixtureUI.setSwitch("ai.recordingFallback", on: false, in: app, towardEnd: true)
        tap("ai.list", in: app, towardEnd: true)
        let notice = app.staticTexts["ai.notice"].firstMatch
        FixtureUI.read(notice, in: app)
        XCTAssertEqual(notice.label, "2 compatible models.")
        tap("ai.probe", in: app, towardEnd: false)
        FixtureUI.wait(notice, until: NSPredicate(format: "exists == true AND label CONTAINS 'Rate limit'"))
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
#endif
