import Foundation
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
        func confirm(keep: Bool, file: StaticString = #filePath, line: UInt = #line) {
            let alert = app.alerts.firstMatch
            XCTAssertTrue(alert.waitForExistence(timeout: 5), file: file, line: line)
            // Never accept an unrelated system prompt. The interview-specific
            // destructive action must exist even when testing cancellation.
            let leave = NSPredicate(format: "identifier == %@ OR label IN %@",
                                    "interview.discard", ["Rời buổi phỏng vấn", "Leave interview"] as NSArray)
            let stay = NSPredicate(format: "identifier == %@ OR label IN %@",
                                   "interview.keep", ["Tiếp tục phỏng vấn", "Keep practising", "Hủy", "Cancel"] as NSArray)
            let discard = alert.buttons.matching(leave).firstMatch
            XCTAssertTrue(discard.waitForExistence(timeout: 5), file: file, line: line)
            let button = keep ? alert.buttons.matching(stay).firstMatch : discard
            FixtureUI.wait(button, until: NSPredicate(format: "exists == true AND enabled == true AND hittable == true"),
                           file: file, line: line)
            button.tap()
            FixtureUI.wait(alert, until: NSPredicate(format: "exists == false"), file: file, line: line)
        }
        tap("interview.back")
        confirm(keep: true)
        XCTAssertTrue(find("interview.question").waitForExistence(timeout: 5))
        XCTAssertEqual(find("interview.question").label, question)
        tap("interview.back")
        confirm(keep: false)
        XCTAssertTrue(find("interview.start").waitForExistence(timeout: 5))
        XCTAssertFalse(find("interview.question").exists)
    }
}
