import XCTest

/// Audio, routing, interruptions, and permission prompts are separate device
/// tests. These checks must never record or require a US voice on CI.
@MainActor
final class AdvancedNavigationTests: XCTestCase {
    private func launch(denyMic: Bool = true, retellFixture: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString]
        if denyMic { app.launchArguments.append("-denyMic") }
        if retellFixture { app.launchArguments += ["-exerciseSpeech", "-exerciseRoutineAudio"] }
        app.launch()
        let tab = app.tabBars.buttons.element(boundBy: 1)
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        tab.tap()
        show("library.advanced", in: app).tap()
        XCTAssertTrue(app.staticTexts["advanced.home.title"].firstMatch.waitForExistence(timeout: 8))
        return app
    }

    private func show(_ id: String, in app: XCUIApplication,
                      file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let item = app.buttons[id].firstMatch
        FixtureUI.reach(item, in: app, file: file, line: line)
        return item
    }

    func testAllAdvancedModesOpenWithoutPermission() {
        let app = launch()
        let listening = app.staticTexts["advanced.group.listening"].firstMatch
        let speaking = app.staticTexts["advanced.group.speaking"].firstMatch
        FixtureUI.read(listening, in: app, towardEnd: false)
        XCTAssertTrue(["Luyện nghe", "Listening"].contains(listening.label))
        FixtureUI.read(speaking, in: app, towardEnd: true)
        XCTAssertTrue(["Luyện nói", "Speaking"].contains(speaking.label))
        FixtureUI.read(listening, in: app, towardEnd: false)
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
        // Advanced lives inside the Library, so it must always offer the way back.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["library.home.title"].firstMatch.waitForExistence(timeout: 8))
    }

    func testRetellOffersFullFourMinuteRecordingButTimerNeverRequestsMicrophone() {
        let denied = launch(retellFixture: true)
        show("advanced.retell-432", in: denied).tap()
        let clock = denied.staticTexts["advanced.retell.clock"].firstMatch
        FixtureUI.read(clock, in: denied, towardEnd: true)
        XCTAssertEqual(clock.label, "4:00")
        show("advanced.retell.record", in: denied).tap()
        FixtureUI.read(denied.staticTexts["pronunciation.error"].firstMatch, in: denied)
        XCTAssertEqual(clock.label, "4:00", "A denied mic must not start the clock")
        XCTAssertFalse(denied.staticTexts["advanced.retell.recording"].exists)
        show("advanced.retell.start", in: denied).tap()
        XCTAssertTrue(show("advanced.retell.remaining", in: denied).isEnabled)
        XCTAssertFalse(denied.staticTexts["advanced.retell.recording"].exists)
        XCTAssertFalse(denied.alerts.firstMatch.exists)
        denied.terminate()

        let app = launch(denyMic: false, retellFixture: true)
        show("advanced.retell-432", in: app).tap()
        show("advanced.retell.record", in: app).tap()
        // The recorder fixture only accepts .retellFour. A wrong window cannot
        // reach the recording label even if the displayed clock says 4:00.
        FixtureUI.read(app.staticTexts["advanced.retell.recording"].firstMatch, in: app)
        show("advanced.retell.stop", in: app).tap()
        let finish = app.buttons["advanced.retell.finish"].firstMatch
        FixtureUI.wait(finish, until: NSPredicate(format: "exists == true AND enabled == true"))
        show("advanced.retell.finish", in: app).tap()
        show("advanced.retell.replay", in: app).tap()
        XCTAssertTrue(show("advanced.retell.next", in: app).isEnabled)
        XCTAssertFalse(app.alerts.firstMatch.exists)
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
