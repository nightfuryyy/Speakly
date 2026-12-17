import XCTest

@MainActor
final class InterviewBankTests: XCTestCase {
    func testBankOpensBilinguallyWithoutSendingAnAnswer() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString]
        app.launch()
        let tab = app.tabBars.buttons.element(boundBy: 1)
        XCTAssertTrue(tab.waitForExistence(timeout: 8))
        tab.tap()
        func find(_ id: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: id).firstMatch
        }
        func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
            FixtureUI.tap(find(id), in: app, file: file, line: line)
        }
        tap("library.interview")
        XCTAssertTrue(find("interview.track").waitForExistence(timeout: 6))
        XCTAssertTrue(find("interview.level").exists)
        tap("interview.start")
        XCTAssertTrue(find("interview.question").waitForExistence(timeout: 6))
        XCTAssertFalse(find("interview.question").label.isEmpty)
        XCTAssertFalse(find("interview.translation").label.isEmpty)
        tap("interview.reveal")
        let hint = find("interview.hint")
        FixtureUI.reach(hint, in: app)
        XCTAssertFalse(hint.label.isEmpty)
        XCTAssertFalse(find("library.audio.stop").exists)

        let question = find("interview.question").label
        func confirm(_ id: String, _ vi: String, _ en: String) {
            let option = NSPredicate(format: "identifier == %@ OR label == %@ OR label == %@", id, vi, en)
            let button = app.buttons.matching(option).firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 5))
            button.tap()
        }
        tap("interview.back")
        confirm("interview.keep", "Tiếp tục phỏng vấn", "Keep practising")
        XCTAssertTrue(find("interview.question").waitForExistence(timeout: 5))
        XCTAssertEqual(find("interview.question").label, question)
        tap("interview.back")
        confirm("interview.discard", "Rời buổi phỏng vấn", "Leave interview")
        XCTAssertTrue(find("interview.start").waitForExistence(timeout: 5))
        XCTAssertFalse(find("interview.question").exists)
    }
}
