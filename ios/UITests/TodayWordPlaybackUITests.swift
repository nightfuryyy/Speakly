#if targetEnvironment(simulator)
import Foundation
import XCTest

@MainActor
final class TodayWordPlaybackUITests: XCTestCase {
    func testWordIsASeparateAccessibleListenActionAndDoesNotAdvanceOrUseMic() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-showTodayWords", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en"]
        app.launch()
        let prompt = app.staticTexts["lesson.prompt"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 12))
        XCTAssertEqual(prompt.label, "Could I get an iced latte, please?")

        let word = app.buttons["today.word.6"].firstMatch
        FixtureUI.tap(word, in: app)
        FixtureUI.wait(word, until: NSPredicate(format: "label == %@", "Stop word please"))
        FixtureUI.wait(word, until: NSPredicate(format: "label == %@", "Listen to word please"))
        let steps = app.descendants(matching: .any).matching(identifier: "today.steps").firstMatch
        XCTAssertTrue(steps.label.contains("Step 1 of 3"))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        XCTAssertFalse(app.buttons["audio.replay"].exists)
        let example = app.buttons["audio.sample"]
        FixtureUI.tap(example, in: app)
        FixtureUI.wait(steps, until: NSPredicate(format: "label CONTAINS %@", "Step 2 of 3"))

        FixtureUI.tap(app.buttons["audio.record"], in: app)
        XCTAssertTrue(app.buttons["audio.finish"].waitForExistence(timeout: 5))
        XCTAssertTrue(word.exists)
        XCTAssertFalse(word.isEnabled)
        FixtureUI.tap(app.buttons["audio.finish"], in: app)
        FixtureUI.wait(word, until: NSPredicate(format: "enabled == true"))
        XCTAssertEqual(prompt.label, "Could I get an iced latte, please?")
    }
}
#endif
