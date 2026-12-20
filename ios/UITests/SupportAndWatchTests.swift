#if targetEnvironment(simulator)
import Foundation
import XCTest

@MainActor
final class SupportAndWatchTests: XCTestCase {
    private func launch(_ flag: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en", flag]
        app.launch()
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 12))
        return app
    }

    private func item(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(_ id: String, in app: XCUIApplication,
                     file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.tap(item(id, in: app), in: app, file: file, line: line)
    }

    func testG07LocalReportShowsOnlySafeDetailsAndCanBeClearedWithoutSharing() {
        let app = launch("-denyMic")
        let sentence = app.staticTexts["lesson.prompt"].label
        XCTAssertFalse(sentence.isEmpty)
        tap("audio.record", in: app)
        FixtureUI.wait(item("audio.issue", in: app),
                       until: NSPredicate(format: "exists == true AND value == 'MIC_DENIED'"))
        XCTAssertFalse(item("audio.issue", in: app).label.contains("MIC_DENIED"), "Codes stay off screen")
        XCTAssertTrue(item("audio.issue.settings", in: app).exists)
        XCTAssertEqual(item("settings.open", in: app).label, "Settings")
        tap("settings.open", in: app)
        XCTAssertFalse(item("probe.marker", in: app).exists)
        tap("settings.diagnostics", in: app)
        let preview = item("support.preview", in: app)
        FixtureUI.wait(preview, until: NSPredicate(format: "exists == true AND label CONTAINS 'MIC_DENIED'"))
        let text = preview.label
        XCTAssertTrue(text.hasPrefix("Speakly "))
        XCTAssertTrue(text.contains(" · iOS "))
        XCTAssertFalse(text.contains(sentence))
        XCTAssertFalse(text.contains("://"))
        XCTAssertFalse(text.contains("/"))
        XCTAssertFalse(item("support.empty", in: app).exists)
        // Do not open a share sheet or send any data to another app.
        FixtureUI.reach(item("support.share", in: app), in: app)
        tap("support.clear", in: app)
        XCTAssertTrue(item("support.empty", in: app).waitForExistence(timeout: 6))
        FixtureUI.wait(preview, until: NSPredicate(format: "exists == true AND NOT (label CONTAINS 'MIC_DENIED')"))
        XCTAssertFalse(item("support.clear", in: app).isEnabled)
        XCTAssertTrue(preview.label.hasPrefix("Speakly "))
        tap("support.updateCheck", in: app)
        FixtureUI.read(item("probe.marker", in: app), in: app)
    }

    func testW34WatchFiltersResetAndRejectedHandoffPreservesTheLesson() {
        let app = launch("-watchOpenBlocked")
        let sentence = app.staticTexts["lesson.prompt"].label
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 1), in: app)
        tap("library.media", in: app)
        tap("media.watch", in: app)
        // This ID exists only for a discarded URL action. Never fall back to opening a real link.
        let first = item("watch.blocked.watch:0430c4f701e504d7", in: app)
        FixtureUI.reach(first, in: app)
        XCTAssertEqual(first.label, "Open original: They meet")
        tap("watch.filter", in: app)
        let level = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "B1–B2")).firstMatch
        FixtureUI.tap(level, in: app)
        let hiring = item("watch.blocked.watch:ca1907d1918bf2b9", in: app)
        FixtureUI.reach(hiring, in: app)
        XCTAssertEqual(hiring.label, "Open original: Choosing hiring criteria")
        XCTAssertFalse(first.exists)
        let search = app.searchFields.firstMatch
        if !search.exists || !search.isHittable { app.swipeDown() }
        FixtureUI.tap(search, in: app)
        search.typeText("They meet")
        tap("watch.clear", in: app)
        FixtureUI.reach(first, in: app)
        XCTAssertFalse(item("watch.clear", in: app).exists)
        first.tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 6))
        XCTAssertTrue(alert.staticTexts["Couldn’t open this source"].exists)
        FixtureUI.tap(alert.buttons.firstMatch, in: app)
        FixtureUI.wait(alert, until: NSPredicate(format: "exists == false"))
        FixtureUI.reach(first, in: app)
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 0), in: app)
        FixtureUI.wait(app.staticTexts["lesson.prompt"], until: NSPredicate(format: "exists == true AND label == %@", sentence))
    }
}
#endif
