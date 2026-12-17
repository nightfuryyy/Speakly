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
        func tap(_ id: String) {
            let view = find(id)
            _ = view.waitForExistence(timeout: 2)
            for _ in 0..<3 {
                if view.exists && view.isHittable { break }
                app.swipeUp()
            }
            XCTAssertTrue(view.waitForExistence(timeout: 5), id)
            XCTAssertTrue(view.isHittable, id)
            view.tap()
        }
        tap("library.interview")
        XCTAssertTrue(find("interview.track").waitForExistence(timeout: 6))
        XCTAssertTrue(find("interview.level").exists)
        tap("interview.start")
        XCTAssertTrue(find("interview.question").waitForExistence(timeout: 6))
        XCTAssertFalse(find("interview.question").label.isEmpty)
        XCTAssertFalse(find("interview.translation").label.isEmpty)
        tap("interview.reveal")
        XCTAssertTrue(find("interview.hint").waitForExistence(timeout: 5))
        XCTAssertFalse(find("library.audio.stop").exists)
    }
}
