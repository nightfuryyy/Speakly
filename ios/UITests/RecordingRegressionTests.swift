import Foundation
import XCTest

@MainActor
final class RecordingRegressionTests: XCTestCase {
    private func launch(rejectSecond: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-mockRecording", "-fixtureRun", UUID().uuidString,
                               "-speakly.locale", "en"] + (rejectSecond ? ["-mockRecordingRejectSecond"] : [])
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
        expectText("SPEECH_NOT_DETECTED", in: app.staticTexts["audio.issue"])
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
}
