import Foundation
import XCTest

@MainActor
final class RecordingRegressionTests: XCTestCase {
    private func launch(rejectSecond: Bool = false, recovery: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-mockRecording", "-fixtureRun", UUID().uuidString,
                               "-speakly.locale", "en"] + (rejectSecond ? ["-mockRecordingRejectSecond"] : [])
        if recovery { app.launchArguments += ["-exerciseAudioRecovery"] }
        app.launch()
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 12))
        return app
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(_ id: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.tap(app.buttons[id].firstMatch, in: app, file: file, line: line)
    }

    private func expectText(_ text: String, in item: XCUIElement,
                            file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.wait(item, until: NSPredicate(format: "exists == true AND label CONTAINS %@", text),
                       file: file, line: line)
    }

    private func record(in app: XCUIApplication) {
        tap("audio.record", in: app)
        tap("audio.finish", in: app)
    }

    private func requestReview(in app: XCUIApplication, send: Bool) {
        tap("recording.review", in: app)
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 8))
        let predicate = send
            ? NSPredicate(format: "identifier == %@ OR label == %@", "recording.confirm", "Send recording")
            : NSPredicate(format: "label == %@", "Keep on device")
        let button = alert.buttons.matching(predicate).firstMatch
        FixtureUI.wait(button, until: NSPredicate(format: "exists == true AND enabled == true AND hittable == true"))
        button.tap()
        FixtureUI.wait(alert, until: NSPredicate(format: "exists == false"))
    }

    func testC14FullRecordingFallbackKeepsTheTranscriptAndStopsAfterAuthorizedTurns() {
        let app = launch(recovery: true)
        record(in: app)
        let disclosure = element("recording.disclosure", in: app)
        FixtureUI.reach(disclosure, in: app)
        XCTAssertTrue(disclosure.label.contains("api.groq.com"))
        XCTAssertTrue(disclosure.label.contains("text only"))
        let transcript = element("recording.feedback.transcript", in: app)
        requestReview(in: app, send: false)
        XCTAssertFalse(transcript.exists)
        let start = ContinuousClock.now
        requestReview(in: app, send: true)
        // The recording adapter returns a transcript, then 503, 429, 503,
        // and provides this receipt only on the correct final text-only turn.
        FixtureUI.wait(transcript, until: NSPredicate(format: "exists == true AND label CONTAINS 'Test fallback sample.'"), timeout: 22)
        XCTAssertGreaterThanOrEqual(start.duration(to: .now), .seconds(5))
        let mode = element("recording.feedback.mode", in: app)
        FixtureUI.reach(mode, in: app)
        XCTAssertEqual(mode.label, "Gemini · Text only")
        let receipt = element("recording.feedback.meaning", in: app)
        FixtureUI.reach(receipt, in: app)
        XCTAssertTrue(receipt.label.contains("Verified fallback receipt"))
        XCTAssertFalse(app.buttons["recording.cancel"].exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS 'Do not reveal this diagnosis'"
        )).firstMatch.exists)
    }

    func testC13C15FailedRetryKeepsOldTakeLocalAndFreshTakeNeedsConsent() {
        let app = launch(rejectSecond: true)
        let transcript = element("recording.feedback.transcript", in: app)
        let receipt = element("recording.feedback.meaning", in: app)
        let prior = element("recording.prior", in: app)

        record(in: app)
        expectText("Take 1", in: element("recording.take", in: app))
        requestReview(in: app, send: false)
        XCTAssertFalse(transcript.exists)
        requestReview(in: app, send: true)
        expectText("Synthetic transcript for take 1.", in: transcript)
        expectText("Simulated request 1 for take 1.", in: receipt)

        record(in: app) // The second finish reports silence but retains the first playable take.
        FixtureUI.wait(app.staticTexts["audio.issue"],
                       until: NSPredicate(format: "exists == true AND value == 'SPEECH_NOT_DETECTED'"))
        expectText("previous take, locally only", in: prior)
        XCTAssertFalse(app.buttons["recording.review"].exists)
        XCTAssertFalse(transcript.exists)
        tap("audio.replay", in: app)
        expectText("previous take, locally only", in: prior)
        XCTAssertFalse(app.buttons["recording.review"].exists)

        record(in: app) // A fresh successful take is eligible only for its own confirmation.
        expectText("Take 2", in: element("recording.take", in: app))
        XCTAssertFalse(transcript.exists)
        requestReview(in: app, send: false)
        XCTAssertFalse(transcript.exists)
        requestReview(in: app, send: true)
        expectText("Synthetic transcript for take 3.", in: transcript)
        // One affirmative send per successful reviewed take; replay, failures and canceled alerts did not send.
        expectText("Simulated request 2 for take 3.", in: receipt)
    }

    func testC13C16SameTakeFeedbackSurvivesCompareAndReplayButNotSentenceChange() {
        let app = launch()
        let transcript = element("recording.feedback.transcript", in: app)
        let receipt = element("recording.feedback.meaning", in: app)
        let prompt = app.staticTexts["lesson.prompt"]
        let original = prompt.label

        record(in: app)
        requestReview(in: app, send: true)
        expectText("Synthetic transcript for take 1.", in: transcript)
        expectText("Simulated request 1 for take 1.", in: receipt)
        let firstResult = receipt.label

        tap("compare.section", in: app)
        tap("compare.transcribe", in: app)
        let local = element("compare.draft", in: app)
        FixtureUI.wait(local, until: NSPredicate(format: "exists == true AND value CONTAINS %@", "One offline fixture word."))
        tap("compare.check", in: app)
        let mismatch = app.descendants(matching: .any).matching(
            NSPredicate(format: "label BEGINSWITH 'Missing:' OR label BEGINSWITH 'Extra:' OR label CONTAINS ' → '")
        ).firstMatch
        XCTAssertTrue(mismatch.waitForExistence(timeout: 8))
        XCTAssertFalse(transcript.exists)

        tap("compare.section", in: app)
        expectText("Synthetic transcript for take 1.", in: transcript)
        XCTAssertEqual(receipt.label, firstResult)
        tap("audio.replay", in: app)
        // The transient playback hides then remounts the panel, not a second provider request.
        FixtureUI.wait(app.buttons["audio.replay"].firstMatch,
                       until: NSPredicate(format: "exists == true AND enabled == true"))
        expectText("Synthetic transcript for take 1.", in: transcript)
        XCTAssertEqual(receipt.label, firstResult)

        tap("lesson.next", in: app)
        FixtureUI.wait(prompt, until: NSPredicate(format: "exists == true AND label != %@", original))
        XCTAssertFalse(transcript.exists)
        XCTAssertFalse(app.buttons["audio.replay"].exists)
        XCTAssertFalse(app.buttons["recording.review"].exists)
        tap("lesson.previous", in: app)
        FixtureUI.wait(prompt, until: NSPredicate(format: "exists == true AND label == %@", original))
        XCTAssertFalse(transcript.exists)
        XCTAssertFalse(app.buttons["recording.review"].exists)
    }

    func testFastLocalMatchEditsReplayAndOptInOnlyOnTheSamePrompt() {
        let app = launch()
        let original = app.staticTexts["lesson.prompt"].label
        let score = element("compare.score", in: app)
        let draft = element("compare.draft", in: app)
        record(in: app)
        XCTAssertFalse(score.exists)
        tap("compare.transcribe", in: app) // Replay and this action are siblings, no disclosure step.
        expectText("words · ", in: score)
        XCTAssertFalse(score.label.contains("100%"))
        tap("compare.clear", in: app)
        FixtureUI.tap(draft, in: app)
        // Match words even without punctuation, independent of keyboard smart punctuation.
        let edited = original.components(separatedBy: .punctuationCharacters).joined().lowercased()
        draft.typeText(edited)
        FixtureUI.wait(draft, until: NSPredicate(format: "value == %@", edited))
        tap("compare.check", in: app)
        expectText("100%", in: score)
        tap("compare.section", in: app)
        tap("audio.replay", in: app)
        tap("compare.reopen", in: app)
        expectText("100%", in: score)
        XCTAssertEqual(draft.value as? String, edited)
        FixtureUI.setSwitch("compare.automatic", on: true, in: app)
        record(in: app)
        expectText("words · ", in: score)
        XCTAssertFalse(score.label.contains("100%"), "The new take must not reuse the user's edit.")
        tap("lesson.next", in: app)
        record(in: app)
        XCTAssertFalse(score.exists)
        XCTAssertFalse(app.switches["compare.automatic"].exists)
    }

}
