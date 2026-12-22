#if targetEnvironment(simulator)
import CoreGraphics
import Foundation
import UIKit
import XCTest

/// Sample only synthetic UI in memory. No image files, attachments or learner content.
@MainActor
func assertStudyPalette(file: StaticString = #filePath, line: UInt = #line) {
    let side = 96
    var bytes = [UInt8](repeating: 0, count: side * side * 4)
    guard let image = XCUIScreen.main.screenshot().image.cgImage,
          let space = CGColorSpace(name: CGColorSpace.sRGB) else {
        XCTFail("Could not sample simulator colors", file: file, line: line)
        return
    }
    let rendered = bytes.withUnsafeMutableBytes { buffer -> Bool in
        guard let context = CGContext(data: buffer.baseAddress, width: side, height: side,
                                      bitsPerComponent: 8, bytesPerRow: side * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        return true
    }
    XCTAssertTrue(rendered, file: file, line: line)
    // Ignore navigation and tab bars. Require both the page and reading surface,
    // allowing for antialiasing, appearance changes, localization and dynamic text.
    var canvas = 0, paper = 0
    for y in 20..<76 {
        for x in 0..<side {
            let i = (y * side + x) * 4
            let r = Int(bytes[i]), g = Int(bytes[i + 1]), b = Int(bytes[i + 2])
            func matches(_ red: Int, _ green: Int, _ blue: Int) -> Bool {
                abs(r - red) <= 1 && abs(g - green) <= 1 && abs(b - blue) <= 1
            }
            if matches(248, 246, 241) || matches(29, 30, 27) { canvas += 1 }
            if matches(253, 252, 249) || matches(40, 41, 37) { paper += 1 }
        }
    }
    XCTAssertGreaterThan(canvas, 100, "Missing Speakly canvas", file: file, line: line)
    XCTAssertGreaterThan(paper, 100, "Missing Speakly reading surface", file: file, line: line)
}

/// Only fresh, local fixture data. Screenshot observations are not a pixel-match or device gate.
@MainActor
final class VisualParityUITests: XCTestCase {
    private let labels = ["Hôm nay", "Kho bài", "Ôn tập", "Tiến độ"]

    private func launch(english: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-showTodayWords", "-speakly.locale", english ? "en" : "vi"]
        app.launch()
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 12))
        return app
    }

    private func element(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    // Visible without scrolling: an element can "exist" in an offscreen SwiftUI stack.
    private func onScreen(_ item: XCUIElement, _ app: XCUIApplication,
                          file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(item.waitForExistence(timeout: 8), file: file, line: line)
        let frame = item.frame
        XCTAssertFalse(frame.isEmpty || frame.isInfinite, file: file, line: line)
        XCTAssertTrue(app.frame.insetBy(dx: -1, dy: -1).contains(frame), file: file, line: line)
    }

    private func select(_ index: Int, _ app: XCUIApplication, atCenter: Bool = false) {
        let button = app.tabBars.buttons.element(boundBy: index)
        onScreen(button, app)
        XCTAssertEqual(button.label, labels[index])
        XCTAssertTrue(button.isHittable)
        if atCenter {
            button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } else {
            button.tap()
        }
        FixtureUI.wait(button, until: NSPredicate(format: "selected == true"))
    }

    // Only app-window images at fixed synthetic states; do not attach the system screen,
    // raw logs, an accessibility tree, a live reply or typed user data.
    private func capture(_ name: String, _ app: XCUIApplication,
                         file: StaticString = #filePath, line: UInt = #line) {
        // XCTest can expose the accessibility-modal custom guide as an alert.
        // Permit that one app-owned container only, not a permission or consent
        // dialog, including one presented above the guide.
        let alerts = app.alerts.allElementsBoundByIndex
        let isFixtureGuide = name == "assistant" && alerts.count == 1
            && alerts[0].descendants(matching: .any).matching(identifier: "assistant.question").firstMatch.exists
            && alerts[0].buttons["assistant.close"].firstMatch.exists
        let clean = (alerts.isEmpty || isFixtureGuide) && !app.keyboards.firstMatch.exists
        XCTAssertTrue(clean, "Unexpected alert or keyboard in the \(name) fixture", file: file, line: line)
        guard clean else { return }
        let shot = XCTAttachment(data: app.windows.firstMatch.screenshot().pngRepresentation, uniformTypeIdentifier: "public.png")
        shot.name = "speakly-parity-" + name
        shot.lifetime = .keepAlways
        add(shot)
    }

    // Supports both the old native sheet and the anchored guide for before/after capture.
    // Compare the two on the same simulator with fresh local fixture data.
    func testCaptureBundledRootsAndAssistant() {
        let app = launch()
        let sentence = app.staticTexts["lesson.prompt"].label
        XCTAssertFalse(sentence.isEmpty)
        capture("today", app)
        let helper = app.buttons["assistant.open"]
        XCTAssertEqual(helper.label, "Trợ lý ảo")
        FixtureUI.tap(helper, in: app)
        XCTAssertTrue(element("assistant.question", app).waitForExistence(timeout: 8))
        capture("assistant", app)
        let closePanel = app.buttons["assistant.close"].firstMatch
        let close = closePanel.exists ? closePanel : app.buttons["Xong"].firstMatch
        FixtureUI.tap(close, in: app)
        for (index, name) in ["library", "review", "progress"].enumerated() {
            select(index + 1, app)
            // Verify an actual destination, not just highlighted bottom chrome.
            switch name {
            case "library":
                XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN %@", ["library.home.title", "library.studio"])).firstMatch.waitForExistence(timeout: 8))
                if element("library.home.title", app).exists {
                    // On the candidate, this entry is disabled while the bundled media index loads.
                    // Wait in place: scrolling to a readiness probe would alter the reference frame.
                    FixtureUI.wait(element("library.nav.films", app), until: NSPredicate(format: "exists == true AND enabled == true"))
                }
            case "review":
                if app.buttons["review.sentences"].firstMatch.exists &&
                    !app.segmentedControls.firstMatch.exists {
                    XCTAssertTrue(app.staticTexts["review.empty"].firstMatch.waitForExistence(timeout: 8))
                } else {
                    XCTAssertTrue(app.segmentedControls.firstMatch.waitForExistence(timeout: 8))
                }
            default:
                let label = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Câu đã luyện")).firstMatch
                XCTAssertTrue(label.waitForExistence(timeout: 8))
            }
            capture(name, app)
        }
        select(1, app)
        FixtureUI.tap(app.buttons["library.advanced"].firstMatch, in: app)
        XCTAssertTrue(element("advanced.micro-dictation", app).waitForExistence(timeout: 8))
        capture("advanced", app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        select(0, app)
        XCTAssertEqual(app.staticTexts["lesson.prompt"].label, sentence)
    }

    private func revealStudio(_ app: XCUIApplication) -> XCUIElement {
        let disclosure = app.buttons["today.shortcuts.disclosure"]
        // AX collapses the shortcuts. Activate the real control, never a test-only route.
        if disclosure.exists && !app.buttons["today.shortcuts.studio"].exists {
            FixtureUI.tap(disclosure, in: app)
        }
        let studio = app.buttons["today.shortcuts.studio"]
        FixtureUI.reach(studio, in: app)
        return studio
    }

    func testFourTabsShareOneNavigationBarAndKeepTheirHeadings() {
        let app = launch()
        let tabs = app.tabBars.firstMatch
        XCTAssertEqual(tabs.buttons.count, labels.count)
        for (index, id) in ["today.heading", "library.home.title", "review.home.title", "progress.home.title"].enumerated() {
            select(index, app, atCenter: true)
            // UIKit can expose padding around its selected capsule as part of
            // an accessibility rectangle. Verify distinct 44-point target
            // centres, in the same selection, and activate each centre above.
            let frames = tabs.buttons.allElementsBoundByIndex.map(\.frame)
            XCTAssertEqual(frames.count, labels.count)
            for frame in frames {
                XCTAssertFalse(frame.isEmpty || frame.isInfinite)
                XCTAssertTrue(app.frame.insetBy(dx: -1, dy: -1).contains(frame))
                XCTAssertGreaterThanOrEqual(frame.width, 43.5)
                XCTAssertGreaterThanOrEqual(frame.height, 43.5)
            }
            for (left, right) in zip(frames, frames.dropFirst()) {
                // Each actual hit centre must have its own 44pt slot even
                // when native visual padding extends across a slot edge.
                XCTAssertGreaterThanOrEqual(right.midX - left.midX, 43.5)
            }
            let heading = element(id, app)
            onScreen(heading, app)
            XCTAssertFalse(heading.label.isEmpty)
            XCTAssertLessThanOrEqual(heading.frame.maxY, tabs.frame.minY + 1)
            let helper = app.buttons["assistant.open"].firstMatch
            onScreen(helper, app)
            XCTAssertTrue(helper.isHittable)
            XCTAssertEqual(helper.label, "Trợ lý ảo")
            let settings = app.buttons["settings.open"].firstMatch
            onScreen(settings, app)
            XCTAssertEqual(helper.frame.midY, settings.frame.midY, accuracy: 4, "Both live in the navigation bar.")
            XCTAssertLessThan(helper.frame.maxX, settings.frame.midX)
            XCTAssertLessThan(settings.frame.midY, heading.frame.minY)
            if index == 0 {
                // One tap to each speaking mode, before any scrolling.
                for id in ["shell.conversation", "shell.interview"] { onScreen(app.buttons[id].firstMatch, app) }
            }
        }
        select(0, app, atCenter: true)
        XCTAssertTrue(revealStudio(app).isEnabled)
        verifyTodayBookmarkList(app)
    }

    private func verifyTodayBookmarkList(_ app: XCUIApplication) {
        let original = app.staticTexts["lesson.prompt"].label
        let saved = app.buttons["today.shortcuts.saved"].firstMatch
        if !saved.exists { FixtureUI.tap(app.buttons["today.shortcuts.disclosure"], in: app, towardEnd: false) }
        let close = app.buttons["practice.shortcut.close"].firstMatch
        let empty = app.staticTexts["bookmarks.empty"].firstMatch
        FixtureUI.tap(saved, in: app, towardEnd: false)
        FixtureUI.read(empty, in: app)
        FixtureUI.tap(close, in: app)
        FixtureUI.bookmark(app)
        FixtureUI.tap(app.buttons["lesson.next"].firstMatch, in: app, towardEnd: true)
        FixtureUI.wait(app.staticTexts["lesson.prompt"], until: NSPredicate(format: "label != %@", original))
        FixtureUI.tap(saved, in: app, towardEnd: false)
        let row = app.buttons["bookmarks.open.0-0"].firstMatch
        FixtureUI.reach(row, in: app)
        XCTAssertTrue(row.label.contains(original))
        XCTAssertFalse(app.staticTexts["review.front"].exists, "Today's bookmark list is not graded review.")
        row.tap()
        FixtureUI.wait(app.staticTexts["lesson.prompt"], until: NSPredicate(format: "label == %@", original))
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 0).isSelected)
        FixtureUI.tap(saved, in: app, towardEnd: false)
        FixtureUI.tap(app.buttons["bookmarks.remove.0-0"].firstMatch, in: app)
        FixtureUI.read(empty, in: app)
        FixtureUI.tap(close, in: app)
    }

    private func waitForWindowAspect(_ window: XCUIElement, landscape: Bool,
                                     file: StaticString = #filePath, line: UInt = #line) {
        let deadline = ContinuousClock.now.advanced(by: .seconds(12))
        repeat {
            let size = window.frame.size
            if size.width > 0, size.height > 0,
               (landscape ? size.width > size.height : size.height > size.width) { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        } while ContinuousClock.now < deadline
        XCTFail(landscape ? "App window never became landscape" : "App window never became portrait",
                file: file, line: line)
    }

    func testAssistantKeyboardAndRotationKeepActionsAndSentenceReachable() {
        addTeardownBlock { await MainActor.run { XCUIDevice.shared.orientation = .portrait } }
        let app = launch(english: true)
        let sentence = app.staticTexts["lesson.prompt"].label
        let window = app.windows.firstMatch
        waitForWindowAspect(window, landscape: false)
        FixtureUI.tap(app.buttons["assistant.open"], in: app)
        let question = element("assistant.question", app)
        FixtureUI.tap(question, in: app)
        question.typeText("Hello")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 6))
        XCTAssertTrue(String(describing: question.value).contains("Hello"))
        let done = app.buttons["assistant.close"].firstMatch
        onScreen(done, app)
        XCTAssertTrue(done.isHittable)
        XCTAssertLessThanOrEqual(done.frame.maxY, keyboard.frame.minY + 1)
        let send = app.buttons["assistant.ask"].firstMatch
        FixtureUI.reach(send, in: app)
        XCTAssertTrue(send.isEnabled)
        if keyboard.exists { XCTAssertLessThan(send.frame.midY, keyboard.frame.minY) }
        // On small/AX phones editing must not strand the learner. Return via a real
        // tap even if the OS cannot fit the whole composer above the software keyboard.
        done.tap()
        FixtureUI.wait(question, until: NSPredicate(format: "exists == false"))
        FixtureUI.wait(keyboard, until: NSPredicate(format: "exists == false"))
        XCTAssertEqual(app.staticTexts["lesson.prompt"].label, sentence)
        // Wait for the actual app layout, not an exact transposition of a
        // reported window size that can change with system/keyboard chrome.
        XCUIDevice.shared.orientation = .landscapeLeft
        waitForWindowAspect(window, landscape: true)
        let studio = revealStudio(app)
        XCTAssertTrue(studio.isHittable)
        XCTAssertTrue(window.frame.intersects(studio.frame))
        XCUIDevice.shared.orientation = .portrait
        waitForWindowAspect(window, landscape: false)
        XCTAssertEqual(app.staticTexts["lesson.prompt"].label, sentence)
        FixtureUI.tap(app.buttons["assistant.open"], in: app)
        XCTAssertTrue(question.waitForExistence(timeout: 6))
        XCTAssertFalse(String(describing: question.value).contains("Hello"))
    }
    private func librarySearch(_ query: String, _ app: XCUIApplication) -> XCUIElement {
        FixtureUI.tap(app.tabBars.buttons["Library"], in: app)
        let search = element("library.home.search", app)
        FixtureUI.tap(search, in: app)
        search.typeText(query)
        return search
    }

    func testLibraryQueryOpensExactSentenceAndRestoresFilter() {
        let app = launch(english: true)
        let search = librarySearch("latte", app)
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 8))
        let result = element("library.match.sentence.0-0", app)
        FixtureUI.tap(result, in: app)
        let prompt = element("library.prompt", app)
        FixtureUI.wait(prompt, until: NSPredicate(format: "exists == true AND label == %@", "Could I get an iced latte, please?"))
        FixtureUI.wait(keyboard, until: NSPredicate(format: "exists == false"))
        FixtureUI.tap(app.navigationBars.buttons.element(boundBy: 0), in: app)
        XCTAssertTrue(search.waitForExistence(timeout: 8))
        XCTAssertEqual(search.value as? String, "latte")
        FixtureUI.wait(keyboard, until: NSPredicate(format: "exists == false"))
        let filter = app.buttons["library.home.filter"].firstMatch
        FixtureUI.tap(filter, in: app)
        let choose = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label == %@", "library.filter.songs", "Songs")).firstMatch
        FixtureUI.tap(choose, in: app)
        FixtureUI.wait(filter, until: NSPredicate(format: "exists == true AND value == %@", "Songs"))
        let empty = element("library.home.empty", app)
        FixtureUI.read(empty, in: app)
        XCTAssertFalse(result.exists)
        FixtureUI.tap(element("library.home.clear", app), in: app)
        XCTAssertFalse(empty.exists)
    }

    func testLibraryFilmMatchOpensSpecificNonfirstCue() {
        let app = launch(english: true)
        _ = librarySearch("I heard you the first time", app)
        let match = element("library.match.film.film:f7349c44afc52f94.1", app)
        FixtureUI.tap(match, in: app)
        let picker = element("media.film.cue", app)
        FixtureUI.reach(picker, in: app)
        let selection = [picker.label, picker.value as? String ?? ""].joined(separator: " ")
        XCTAssertTrue(selection.contains("2 · 1:53"))
        let line = app.staticTexts["I heard you the first time."].firstMatch
        FixtureUI.read(line, in: app)
        let previous = app.buttons["media.film.previous"].firstMatch
        FixtureUI.reach(previous, in: app, towardEnd: false)
        XCTAssertTrue(previous.isEnabled)
        previous.tap()
        FixtureUI.wait(previous, until: NSPredicate(format: "exists == true AND enabled == false"))
        FixtureUI.reach(picker, in: app, towardEnd: false)
        let first = [picker.label, picker.value as? String ?? ""].joined(separator: " ")
        XCTAssertTrue(first.contains("1 · 3:40"))
        FixtureUI.read(app.staticTexts["Well, would you mind if I sat down?"].firstMatch, in: app)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

}
#endif
