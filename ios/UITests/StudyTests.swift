import XCTest

@MainActor
final class StudyTests: XCTestCase {
    private func launch(_ args: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting"] + args
        app.launch()
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 10))
        return app
    }

    private func tap(_ id: String, in app: XCUIApplication) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: 5), id)
        for _ in 0..<3 where !button.isHittable { app.swipeUp() }
        XCTAssertTrue(button.isHittable, id)
        button.tap()
    }

    func testOfflineLoopAndResume() {
        let app = launch()
        let first = app.staticTexts["lesson.prompt"].label
        tap("audio.sample", in: app)
        XCTAssertTrue(app.buttons["audio.sample"].waitForExistence(timeout: 5))
        tap("audio.record", in: app)
        tap("audio.finish", in: app)
        tap("audio.replay", in: app)
        XCTAssertTrue(app.buttons["audio.sample"].waitForExistence(timeout: 5))
        tap("lesson.next", in: app)
        let next = app.staticTexts["lesson.prompt"].label
        XCTAssertNotEqual(next, first)
        XCTAssertFalse(app.buttons["audio.replay"].exists)
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.staticTexts["lesson.prompt"].label, next)
    }

    func testDeniedMicLeavesStudyAvailable() {
        let app = launch(["-denyMic"])
        tap("audio.record", in: app)
        XCTAssertTrue(app.staticTexts["audio.issue"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["audio.issue"].label.contains("MIC_DENIED"))
        tap("audio.sample", in: app)
        XCTAssertTrue(app.buttons["audio.sample"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["lesson.next"].isEnabled)
    }
}
