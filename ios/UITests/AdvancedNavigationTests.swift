import XCTest

/// Audio, routing, interruptions, and permission prompts are separate device
/// tests. These checks must never record or require a US voice on CI.
@MainActor
final class AdvancedNavigationTests: XCTestCase {
    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-denyMic"]
        app.launch()
        let tab = app.tabBars.buttons.element(boundBy: 4)
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        XCTAssertTrue(["Nâng cao", "Advanced"].contains(tab.label))
        tab.tap()
        return app
    }

    private func show(_ id: String, in app: XCUIApplication) -> XCUIElement {
        let item = app.buttons[id].firstMatch
        if !item.waitForExistence(timeout: 2) { app.swipeUp() }
        XCTAssertTrue(item.waitForExistence(timeout: 5), id)
        for _ in 0..<3 where !item.isHittable { app.swipeUp() }
        XCTAssertTrue(item.isHittable, id)
        return item
    }

    func testAllAdvancedModesOpenWithoutPermission() {
        let app = launch()
        let modes = [
            ("micro-dictation", "listen"), ("gist-detail", "listen"),
            ("sound-transfer", "contrast.play"), ("echo-shadow", "echo.play"),
            ("retell-432", "retell.start"), ("information-gap", "gap.show"),
        ]
        for (mode, control) in modes {
            show("advanced." + mode, in: app).tap()
            _ = show("advanced." + control, in: app)
            XCTAssertFalse(app.alerts.firstMatch.exists)
            if mode == "micro-dictation" { XCTAssertFalse(app.buttons["advanced.check"].exists) }
            if mode == "gist-detail" { XCTAssertFalse(app.buttons["advanced.gist.0.0"].exists) }
            if mode == "sound-transfer" { XCTAssertFalse(app.buttons["advanced.contrast.pick.0"].exists) }
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
    }

    func testInformationGapRetriesThenReversesRoles() {
        let app = launch()
        show("advanced.information-gap", in: app).tap()
        show("advanced.gap.show", in: app).tap()
        show("advanced.gap.pick.0.0", in: app).tap()
        XCTAssertTrue(app.staticTexts["advanced.gap.retry"].waitForExistence(timeout: 5))
        show("advanced.gap.pick.0.1", in: app).tap()
        show("advanced.gap.show", in: app).tap()
        show("advanced.gap.pick.1.2", in: app).tap()
        show("advanced.gap.show", in: app).tap()
        show("advanced.gap.pick.2.0", in: app).tap()
        show("advanced.gap.swap", in: app).tap()
        _ = show("advanced.gap.show", in: app)
        XCTAssertFalse(app.buttons["advanced.gap.swap"].exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
