#if targetEnvironment(simulator)
import XCTest

@MainActor
final class ProductionLaunchUITests: XCTestCase {
    // This starts the normal app on a disposable simulator. Do not add test
    // fixtures, mock services or a launch flag that bypasses the production root.
    func testProductionAppColdLaunchAndRelaunchShowBundledToday() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = []
        for _ in 0..<2 {
            app.launch()
            let prompt = app.staticTexts["lesson.prompt"].firstMatch
            XCTAssertTrue(prompt.waitForExistence(timeout: 35), "The bundled Today lesson must appear")
            XCTAssertEqual(prompt.label, "Could I get an iced latte, please?")
            // The normal app exposes per-word controls without -showTodayWords.
            XCTAssertTrue(app.buttons["today.word.0"].firstMatch.exists)
            FixtureUI.reach(app.buttons["audio.sample"].firstMatch, in: app)
            XCTAssertEqual(app.state, .runningForeground)
            XCTAssertFalse(app.alerts.firstMatch.exists)
            app.terminate()
        }
    }
}
#endif
