#if targetEnvironment(simulator)
import Foundation
import XCTest

@MainActor
final class StudioTopicListenFirstTests: XCTestCase {
    func testC19TopicListHidesAnswersUntilRevealedAndResetsOnSelection() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-mockStudio", "-mockStudioAudio",
                               "-fixtureRun", UUID().uuidString, "-speakly.locale", "en"]
        app.launch()
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 12))

        func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
            FixtureUI.tap(app.buttons[id].firstMatch, in: app, file: file, line: line)
        }
        func read(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
            FixtureUI.read(app.staticTexts[text].firstMatch, in: app, file: file, line: line)
        }
        func noSpoiler(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
            let match = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text))
            XCTAssertFalse(match.firstMatch.exists, "Hidden text leaked into the accessibility tree", file: file, line: line)
        }
        func choose(_ number: Int, label: String, concealed: String? = nil,
                    file: StaticString = #filePath, line: UInt = #line) {
            tap("studio.topic.picker", file: file, line: line)
            if let concealed { noSpoiler(concealed, file: file, line: line) }
            // Target the actionable row in the native picker, not a duplicated
            // accessibility label on its internal text or a background element.
            let key = "studio.topic.option.\(number - 1)"
            let exact = NSPredicate(format: "identifier == %@ OR label == %@", key, label)
            let button = app.buttons.matching(exact).firstMatch
            let option = button.waitForExistence(timeout: 3) ? button : app.menuItems.matching(exact).firstMatch
            guard option.waitForExistence(timeout: 6) else {
                XCTFail("Expected picker action for item \(number)", file: file, line: line)
                return
            }
            XCTAssertEqual(option.label, label, file: file, line: line)
            XCTAssertTrue(option.isEnabled, file: file, line: line)
            // Let XCTest bring the native menu item into view; don't drag the
            // exercise behind the menu (which closes the menu).
            option.tap()
        }
        func at(_ number: Int, file: StaticString = #filePath, line: UInt = #line) {
            let position = app.staticTexts["studio.topic.position"].firstMatch
            FixtureUI.read(position, in: app, file: file, line: line)
            XCTAssertEqual(position.label, "Item \(number)/8", file: file, line: line)
        }

        tap("assistant.open")
        if !app.buttons["Create 8 B1 idioms about work"].exists { tap("assistant.examples.more") }
        tap("Create 8 B1 idioms about work")
        tap("assistant.ask")
        tap("assistant.openDraft")
        tap("studio.generate")
        tap("studio.preview")
        XCTAssertTrue(app.navigationBars["Fixture work idioms"].waitForExistence(timeout: 8))
        at(1)
        let previous = app.buttons["studio.topic.previous"].firstMatch
        FixtureUI.read(previous, in: app)
        XCTAssertFalse(previous.isEnabled)
        XCTAssertEqual(app.switches["studio.topic.listenFirst"].firstMatch.value as? String, "1")
        noSpoiler("cut corners") // also covers its example sentence
        noSpoiler("làm tắt cho nhanh")
        XCTAssertFalse(app.buttons["studio.audio.topic.word.0"].exists)
        tap("studio.topic.reveal")
        read("We should not cut corners on testing.")

        tap("studio.topic.next")
        at(2)
        noSpoiler("cut corners")
        noSpoiler("on the same page")
        let sample = app.buttons["studio.audio.topic.example.1"].firstMatch
        FixtureUI.tap(sample, in: app)
        FixtureUI.wait(sample, until: NSPredicate(format: "label == %@", "Stop example sentence for item 2"))
        noSpoiler("on the same page") // the active player's status must not give away the answer
        tap("studio.topic.previous")
        at(1)
        XCTAssertFalse(app.buttons["studio.audio.stop"].exists)
        noSpoiler("cut corners")

        tap("studio.topic.next")
        tap("studio.topic.reveal")
        read("on the same page")
        let word = app.buttons["studio.audio.topic.word.1"].firstMatch
        FixtureUI.tap(word, in: app)
        FixtureUI.wait(word, until: NSPredicate(format: "label == %@", "Stop word or phrase for item 2"))
        // A stale player, wrong word, or wrong pace returns Retry instead of Play.
        FixtureUI.wait(word, until: NSPredicate(format: "label == %@", "Play word or phrase for item 2"))
        XCTAssertFalse(app.staticTexts["studio.audio.error"].exists)

        choose(8, label: "Item 8", concealed: "a piece of cake") // still anonymized after revealing item two
        at(8)
        let next = app.buttons["studio.topic.next"].firstMatch
        FixtureUI.read(next, in: app)
        XCTAssertFalse(next.isEnabled)
        noSpoiler("a piece of cake")
        FixtureUI.setSwitch("studio.topic.listenFirst", on: false, in: app)
        read("a piece of cake")
        XCTAssertFalse(app.buttons["studio.topic.reveal"].exists)
        choose(2, label: "2. on the same page")
        at(2)
        read("We are on the same page now.") // text mode follows the selected item
        // The answer is below the picker. After reading it, the List may
        // virtualize the earlier switch until we scroll toward the start.
        FixtureUI.setSwitch("studio.topic.listenFirst", on: true, in: app, towardEnd: false)
        noSpoiler("on the same page")
        tap("studio.topic.reveal")
        read("hiểu và thống nhất với nhau")
        tap("studio.topic.reveal")
        noSpoiler("hiểu và thống nhất với nhau")
        noSpoiler("on the same page")
    }
}
#endif
