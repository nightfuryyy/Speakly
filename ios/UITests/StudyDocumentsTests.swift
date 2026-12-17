import XCTest

@MainActor
final class StudyDocumentsTests: XCTestCase {
    func testMyDocumentsEntryDoesNotAutomaticallyOpenFiles() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString]
        app.launch()
        let library = app.tabBars.buttons.element(boundBy: 1)
        XCTAssertTrue(library.waitForExistence(timeout: 8))
        library.tap()
        let link = app.descendants(matching: .any).matching(identifier: "library.documents").firstMatch
        FixtureUI.tap(link, in: app)
        XCTAssertTrue(app.buttons["documents.import"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.sheets.firstMatch.exists)
    }
}
