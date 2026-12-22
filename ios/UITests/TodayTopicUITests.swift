#if targetEnvironment(simulator)
import Foundation
import XCTest

@MainActor
final class TodayTopicUITests: XCTestCase {
    private func item(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(_ id: String, _ app: XCUIApplication, towardEnd: Bool? = nil,
                     file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.tap(item(id, app), in: app, towardEnd: towardEnd, file: file, line: line)
    }

    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en"]
        app.launch()
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 12))
        return app
    }

    private func expect(_ phrase: String, in app: XCUIApplication, committed: Bool = false) {
        let query = committed ? "exists == true AND label == %@ AND value == 'committed'" : "exists == true AND label == %@"
        FixtureUI.wait(app.staticTexts["lesson.prompt"], until: NSPredicate(format: query, phrase))
    }

    private func tab(_ number: Int, _ app: XCUIApplication) {
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: number), in: app)
    }

    private func topics(_ app: XCUIApplication) {
        tap("today.shortcuts.topics", app, towardEnd: false)
        XCTAssertTrue(app.navigationBars["Choose a topic"].waitForExistence(timeout: 8))
    }

    func testTodayChoosesBundledTopicAndRestoresSelectedLessonAndLine() {
        let app = launch()
        expect("Could I get an iced latte, please?", in: app)
        topics(app)
        tap("today.topic.topic:topic-1", app)
        expect("Where can I check in?", in: app, committed: true)
        XCTAssertEqual(app.staticTexts["today.lesson.title"].label, "Travel and airports")
        XCTAssertFalse(app.buttons["practice.shortcut.close"].exists)
        tap("lesson.next", app, towardEnd: true)
        expect("Here is my passport.", in: app, committed: true)
        tab(1, app)
        XCTAssertTrue(item("library.home.title", app).waitForExistence(timeout: 8))
        tab(0, app)
        expect("Here is my passport.", in: app)

        topics(app)
        tap("today.topic.topic:topic-1", app) // Same topic is not a reset.
        expect("Here is my passport.", in: app)
        app.terminate()
        app.launch()
        expect("Here is my passport.", in: app, committed: true)
        XCTAssertFalse(app.buttons["audio.replay"].exists)

        // Finish Travel, then reopen its same last sentence from its bookmark.
        let prompt = app.staticTexts["lesson.prompt"]
        for _ in 2..<8 {
            let previous = prompt.label
            tap("lesson.next", app, towardEnd: true)
            FixtureUI.wait(prompt, until: NSPredicate(format: "exists == true AND label != %@ AND value == 'committed'",
                                                      previous))
        }
        let last = prompt.label
        FixtureUI.bookmark(app)
        tap("lesson.next", app, towardEnd: true)
        XCTAssertTrue(app.buttons["lesson.restart"].waitForExistence(timeout: 8))
        if !item("today.shortcuts.saved", app).exists { tap("today.shortcuts.disclosure", app, towardEnd: false) }
        tap("today.shortcuts.saved", app, towardEnd: false)
        tap("bookmarks.open.1-7", app)
        expect(last, in: app, committed: true)
        XCTAssertFalse(app.buttons["lesson.restart"].exists)
        XCTAssertEqual(item("today.steps", app).label, "Step 1 of 3: Listen")
    }

    func testReturningLearnerStartsWithCompactStepsAndCanOpenThem() {
        let first = launch()
        XCTAssertFalse(item("today.steps.toggle", first).exists, "Newcomers always see the steps")
        first.terminate()

        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-returningLearner", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en"]
        app.launch()
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 12))
        let toggle = app.buttons["today.steps.toggle"].firstMatch
        FixtureUI.wait(toggle, until: NSPredicate(format: "exists == true AND label == %@", "Show practice steps"))
        XCTAssertEqual(item("today.steps", app).label, "Step 1 of 3: Listen")
        XCTAssertGreaterThanOrEqual(toggle.frame.height, 44)
        FixtureUI.tap(toggle, in: app)
        FixtureUI.wait(toggle, until: NSPredicate(format: "label == %@", "Hide practice steps"))
        FixtureUI.tap(toggle, in: app)
        FixtureUI.wait(toggle, until: NSPredicate(format: "label == %@", "Show practice steps"))
    }

    func testTodayTopicCancelBusyGuardAndExactBookmarkAndProgress() {
        let app = launch()
        topics(app)
        tap("practice.shortcut.close", app)
        expect("Could I get an iced latte, please?", in: app)
        tap("audio.record", app, towardEnd: true)
        let choose = item("today.shortcuts.topics", app)
        XCTAssertTrue(choose.exists)
        XCTAssertFalse(choose.isEnabled, "Don't replace a live recording.")
        tap("audio.finish", app)
        FixtureUI.reach(item("audio.replay", app), in: app)
        topics(app)
        tap("today.topic.topic:topic-1", app)
        let travel = "Where can I check in?"
        expect(travel, in: app, committed: true)
        XCTAssertFalse(item("audio.replay", app).exists)

        FixtureUI.bookmark(app)
        tap("audio.record", app, towardEnd: true)
        tap("audio.finish", app)
        FixtureUI.reach(item("audio.replay", app), in: app)
        tab(2, app)
        let prompt = app.staticTexts["review.front"].firstMatch
        FixtureUI.wait(prompt, until: NSPredicate(format: "exists == true AND label == %@",
                                                  "Tôi có thể làm thủ tục ở đâu?"))
        XCTAssertFalse(app.staticTexts["review.solution"].exists)
        tap("review.reveal", app)
        FixtureUI.wait(app.staticTexts["review.solution"].firstMatch,
                       until: NSPredicate(format: "exists == true AND label == %@", travel))

        tab(3, app)
        let row = item("progress.topic.1-0", app)
        FixtureUI.reach(row, in: app)
        FixtureUI.wait(row, until: NSPredicate(format: "exists == true AND value BEGINSWITH %@", "1/8"))
        FixtureUI.tap(row, in: app)
        expect("Here is my passport.", in: app, committed: true)
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 0).isSelected)
    }

    func testSheetAsksBeforeDiscardingAnInterview() {
        let app = launch()
        let direct = item("shell.interview", app)
        if direct.exists && direct.isHittable { FixtureUI.tap(direct, in: app) }
        else {
            tap("shell.today.sections", app)
            FixtureUI.tap(app.buttons["Interview"].firstMatch, in: app)
        }
        let question = app.staticTexts["interview.question"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 8))
        let first = question.label
        let alert = app.alerts.firstMatch
        tap("practice.shortcut.close", app)
        XCTAssertTrue(alert.waitForExistence(timeout: 5), "Done must not silently drop the interview")
        alert.buttons["Stay"].firstMatch.tap()
        FixtureUI.wait(alert, until: NSPredicate(format: "exists == false"))
        XCTAssertEqual(question.label, first)
        tap("practice.shortcut.close", app)
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["Close and discard"].firstMatch.tap()
        FixtureUI.wait(question, until: NSPredicate(format: "exists == false"))
        expect("Could I get an iced latte, please?", in: app)
    }

    func testLearningRoutesKeepBothCursorsWhenReturningToAnotherTab() {
        let app = launch()
        func conversation() {
            let direct = item("shell.conversation", app)
            if direct.exists && direct.isHittable { FixtureUI.tap(direct, in: app) }
            else {
                tap("shell.today.sections", app)
                FixtureUI.tap(app.buttons["Conversation"].firstMatch, in: app)
            }
        }
        func counter(_ phrase: String, file: StaticString = #filePath, line: UInt = #line) {
            // Don't match an inactive tab's retained study view; verify the actual visible step.
            let marker = app.staticTexts.matching(NSPredicate(format: "identifier == %@ AND label == %@", "library.counter", phrase)).firstMatch
            FixtureUI.read(marker, in: app, file: file, line: line)
            XCTAssertEqual(marker.label, phrase, file: file, line: line)
        }

        tab(1, app)
        tap("library.lessons", app, towardEnd: true)
        tap("library.deck.topic:topic-0", app)
        counter("Step 1 of 8")
        tab(0, app)
        conversation()
        FixtureUI.wait(item("library.prompt", app), until: NSPredicate(format: "exists == true AND label == %@", "Hi! What can I get for you?"))
        counter("Step 1 of 4")
        tap("library.input", app)
        item("library.input", app).typeText("A coffee, please.")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 5))
        let doneTyping = app.buttons["library.input.done"].firstMatch
        FixtureUI.wait(doneTyping, until: NSPredicate(format: "exists == true AND hittable == true"))
        doneTyping.tap()
        FixtureUI.wait(keyboard, until: NSPredicate(format: "exists == false"))
        tap("library.next", app, towardEnd: true)
        counter("Step 2 of 4")
        tap("library.reply.history", app)
        XCTAssertTrue(app.staticTexts["A coffee, please."].exists)
        tap("practice.shortcut.close", app)
        tab(1, app)
        counter("Step 1 of 8")
        tap("library.next", app, towardEnd: true)
        counter("Step 2 of 8")
        tab(0, app)
        conversation()
        counter("Step 2 of 4")
        tap("library.quick.options", app)
        tap("library.quick.roleplay", app)
        tap("library.deck.roleplay:cafe", app)
        counter("Step 1 of 4")
        if !item("practice.shortcut.close", app).isHittable { app.navigationBars.buttons.element(boundBy: 0).tap() }
        tap("practice.shortcut.close", app)
        topics(app)
        tap("today.topic.topic:topic-1", app)
        conversation()
        counter("Step 1 of 4")
        FixtureUI.wait(item("library.prompt", app), until: NSPredicate(format: "exists == true AND label == %@", "Where are you flying today?"))
        XCTAssertFalse(item("library.reply.history", app).exists)

    }
}
#endif
