import Foundation
import XCTest

/// XCTest lookups and gestures are IPC. Do not query .isHittable on a
/// missing element (a failed lookup can stall the runner for many seconds).
@MainActor
enum FixtureUI {
    static func wait(_ item: XCUIElement, until predicate: NSPredicate, timeout: TimeInterval = 8,
                     file: StaticString = #filePath, line: UInt = #line) {
        let pending = XCTNSPredicateExpectation(predicate: predicate, object: item)
        XCTAssertEqual(XCTWaiter.wait(for: [pending], timeout: timeout), .completed,
                       "Expected UI state was not reached", file: file, line: line)
    }

    static func reach(_ item: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath,
                      line: UInt = #line) {
        // SwiftUI Lists may not instantiate offscreen rows. Prefer the
        // frame's direction; search both ways only for unmaterialized rows.
        var present = item.exists
        if !present { present = item.waitForExistence(timeout: 2) }
        let deadline = ContinuousClock.now.advanced(by: .seconds(15))
        for attempt in 0...10 {
            if present && item.isHittable { return }
            if attempt == 10 || ContinuousClock.now >= deadline { break }
            let above = present ? item.frame.midY < app.frame.midY : attempt >= 5
            if above {
                app.swipeDown()
            } else {
                app.swipeUp()
            }
            present = item.exists
        }
        XCTFail("Control is missing or not hittable", file: file, line: line)
    }

    static func tap(_ item: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath,
                    line: UInt = #line) {
        reach(item, in: app, file: file, line: line)
        if !item.isEnabled {
            wait(item, until: NSPredicate(format: "enabled == true"), file: file, line: line)
        }
        item.tap()
    }

    static func bookmark(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons["sentence.save"].firstMatch
        tap(button, in: app, file: file, line: line)
        let saved = NSPredicate(format: "exists == true AND enabled == true AND (label == %@ OR label == %@)",
                                "Bỏ lưu", "Remove bookmark")
        wait(button, until: saved, file: file, line: line)
    }
}
