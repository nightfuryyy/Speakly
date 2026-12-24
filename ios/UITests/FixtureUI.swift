import CoreGraphics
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
                       "Expected UI state was not reached: \(predicate.predicateFormat)", file: file, line: line)
    }

    // Use a small controlled drag in the active form/sheet. App-wide swipes
    // can start on the keyboard or skip a full screen in AX landscape.
    private static func scrollWindow(in app: XCUIApplication, within container: XCUIElement?) -> CGRect? {
        let screen = app.frame
        guard screen.width > 0, screen.height > 0 else { return nil }
        var area = screen
        if let container, container.exists {
            let visible = area.intersection(container.frame)
            if visible.height >= 100 { area = visible }
        } else {
            let sheet = app.sheets.firstMatch
            if sheet.exists {
                let visible = area.intersection(sheet.frame)
                if visible.height >= 100 { area = visible }
            }
        }
        let keyboard = app.keyboards.firstMatch
        if keyboard.exists {
            let covered = area.intersection(keyboard.frame)
            if !covered.isEmpty { area.size.height = max(0, covered.minY - area.minY) }
        }
        guard area.height >= 80, area.width >= 44 else { return nil }
        return area
    }

    private static func scroll(_ area: CGRect, towardEnd: Bool, in app: XCUIApplication) {
        let screen = app.frame
        guard screen.width > 0, screen.height > 0 else { return }
        func point(_ fraction: CGFloat) -> XCUICoordinate {
            let dx = (area.midX - screen.minX) / screen.width
            let dy = (area.minY + fraction * area.height - screen.minY) / screen.height
            return app.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: dy))
        }
        let low = point(0.73)
        let high = point(0.27)
        let start = towardEnd ? low : high
        let end = towardEnd ? high : low
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.12)
    }

    static func reach(_ item: XCUIElement, in app: XCUIApplication, towardEnd: Bool? = nil,
                      within container: XCUIElement? = nil, file: StaticString = #filePath, line: UInt = #line) {
        locate(item, in: app, towardEnd: towardEnd, within: container, interactive: true, file: file, line: line)
    }

    /// Read-only labels do not promise an activation point. A live, nonempty
    /// accessibility frame must actually intersect the visible app content.
    /// Never use this instead of reach/tap for switches, buttons or fields.
    static func read(_ item: XCUIElement, in app: XCUIApplication, towardEnd: Bool? = nil,
                     within container: XCUIElement? = nil, file: StaticString = #filePath, line: UInt = #line) {
        locate(item, in: app, towardEnd: towardEnd, within: container, interactive: false, file: file, line: line)
    }

    private static func locate(_ item: XCUIElement, in app: XCUIApplication, towardEnd: Bool?,
                               within container: XCUIElement?, interactive: Bool, file: StaticString, line: UInt) {
        var present = item.exists
        if !present { present = item.waitForExistence(timeout: 2) }
        if interactive && present && item.isHittable { return }
        // The attempt count is the real limit. A busy runner needs about 4 s per drag, so a
        // shorter clock would end the search before it ever turned back.
        let deadline = ContinuousClock.now.advanced(by: .seconds(60))
        var region = scrollWindow(in: app, within: container)
        func visible() -> Bool {
            guard present, let area = region else { return false }
            let frame = item.frame
            return !frame.isEmpty && !frame.isInfinite && !frame.intersection(area).isEmpty
        }
        if !interactive && visible() { return }
        for attempt in 0..<12 {
            guard let area = region, ContinuousClock.now < deadline else { break }
            // An unmaterialized List row can return a zero-sized frame.
            // Search both ways only when no explicit direction was supplied.
            var forward = towardEnd ?? (attempt < 6)
            if present && towardEnd == nil {
                let frame = item.frame
                if !frame.isEmpty && !frame.isInfinite { forward = frame.midY >= area.midY }
            }
            scroll(area, towardEnd: forward, in: app)
            present = item.exists
            if interactive && present && item.isHittable { return }
            // A drag can dismiss a keyboard. Refresh the bounds after it
            // without repeatedly fetching the whole accessibility hierarchy.
            if attempt == 0 || attempt == 5 { region = scrollWindow(in: app, within: container) }
            if !interactive && visible() { return }
        }
        let reason = interactive ? "Target not hittable" : "Target not visible"
        XCTFail(present ? reason : "Target missing", file: file, line: line)
    }

    /// iOS 26.5 reports a row hittable even when a bar pinned over the list covers it, and the tap
    /// then lands on the bar. Scroll on until the whole row is above that bar.
    static func uncover(_ item: XCUIElement, above bar: XCUIElement, in app: XCUIApplication,
                        file: StaticString = #filePath, line: UInt = #line) {
        reach(item, in: app, towardEnd: true, file: file, line: line)
        for _ in 0..<4 where item.frame.maxY > bar.frame.minY - 8 {
            guard let area = scrollWindow(in: app, within: nil) else { break }
            scroll(area, towardEnd: true, in: app)
        }
        XCTAssertLessThanOrEqual(item.frame.maxY, bar.frame.minY - 8, "Target covered", file: file, line: line)
        reach(item, in: app, file: file, line: line)
    }

    static func tap(_ item: XCUIElement, in app: XCUIApplication, towardEnd: Bool? = nil,
                    within container: XCUIElement? = nil, file: StaticString = #filePath, line: UInt = #line) {
        reach(item, in: app, towardEnd: towardEnd, within: container, file: file, line: line)
        if !item.isEnabled {
            wait(item, until: NSPredicate(format: "enabled == true"), file: file, line: line)
        }
        item.tap()
    }


    /// Both a learner and VoiceOver operate this named native switch. Make one
    /// activation only, and require the full 0→1 or 1→0 change on that control.
    static func setSwitch(_ id: String, on: Bool, in app: XCUIApplication, towardEnd: Bool? = nil,
                          file: StaticString = #filePath, line: UInt = #line) {
        let control = app.switches[id].firstMatch
        reach(control, in: app, towardEnd: towardEnd, file: file, line: line)
        if !control.isEnabled {
            wait(control, until: NSPredicate(format: "enabled == true"), file: file, line: line)
        }
        XCTAssertEqual(control.value as? String, on ? "0" : "1", file: file, line: line)
        control.tap()
        wait(control, until: NSPredicate(format: "exists == true AND value == %@", on ? "1" : "0"),
             file: file, line: line)
    }

    static func bookmark(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons["sentence.save"].firstMatch
        tap(button, in: app, file: file, line: line)
        let saved = NSPredicate(format: "exists == true AND enabled == true AND (label == %@ OR label == %@)",
                                "Bỏ lưu", "Remove bookmark")
        wait(button, until: saved, file: file, line: line)
    }
}
