import CoreGraphics
import Foundation
import XCTest

/// Exercises actual navigation, schedule commits and confirmation state with
/// isolated fixture storage. No microphone, real notification or provider calls.
@MainActor
final class ReviewRegressionTests: XCTestCase {
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en"] + extra
        app.launch()
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 12))
        return app
    }

    private func tap(_ name: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.tap(app.buttons[name].firstMatch, in: app, file: file, line: line)
    }

    private func tab(_ number: Int, in app: XCUIApplication) {
        let item = app.tabBars.buttons.element(boundBy: number)
        XCTAssertTrue(item.waitForExistence(timeout: 8))
        item.tap()
    }

    private func openFlashcards(_ app: XCUIApplication) {
        tab(2, in: app)
        FixtureUI.tap(app.buttons["review.startFlashcards"].firstMatch, in: app, towardEnd: false)
    }

    func testManualFlashcardEditsCommitOnlyOnSaveAndDeletionSurvivesRelaunch() {
        let app = launch()
        executionTimeAllowance = 240
        openFlashcards(app)
        let front = "Orbit"
        let originalBack = "Quay"
        let cancelBack = "Bay"
        let editedBack = "Dock"
        let save = app.buttons["card.save"].firstMatch
        let search = app.textFields["review.collection.search"].firstMatch

        func field(_ id: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: id).firstMatch
        }
        func replace(_ entry: XCUIElement, from original: String, with word: String,
                     file: StaticString = #filePath, line: UInt = #line) {
            FixtureUI.reach(entry, in: app, file: file, line: line)
            XCTAssertEqual(entry.value as? String, original, file: file, line: line)
            // For a short, single-line word in this multiline control, tap
            // after the word. A centered accessibility tap can insert inside it.
            entry.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
            entry.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: original.utf16.count))
            entry.typeText(word)
            FixtureUI.wait(entry, until: NSPredicate(format: "exists == true AND value == %@", word),
                           file: file, line: line)
        }
        func searchForCard() {
            FixtureUI.tap(search, in: app)
            search.typeText(front + "\n")
            FixtureUI.wait(app.keyboards.firstMatch, until: NSPredicate(format: "exists == false"))
        }
        func revealCard(file: StaticString = #filePath, line: UInt = #line) {
            // The recall prompt shows the same text. Only the actual
            // collection header toggles expanded editing actions.
            let row = app.buttons.matching(NSPredicate(
                format: "identifier BEGINSWITH %@ AND label == %@", "review.collection.row.", front
            )).firstMatch
            FixtureUI.reach(row, in: app, towardEnd: true, file: file, line: line)
            if row.value as? String != "Expanded" {
                XCTAssertEqual(row.value as? String, "Collapsed", file: file, line: line)
                row.tap()
            }
            FixtureUI.wait(row, until: NSPredicate(format: "exists == true AND value == %@", "Expanded"),
                           file: file, line: line)
            let edit = app.buttons["review.collection.edit"].firstMatch
            FixtureUI.reach(edit, in: app, towardEnd: true, file: file, line: line)
        }

        tap("review.add", in: app)
        XCTAssertFalse(save.isEnabled)
        let forward = field("card.front")
        let backward = field("card.back")
        FixtureUI.tap(forward, in: app)
        forward.typeText(front)
        XCTAssertFalse(save.isEnabled, "One side is not a complete flashcard")
        FixtureUI.tap(backward, in: app)
        backward.typeText(originalBack)
        FixtureUI.tap(save, in: app)
        FixtureUI.wait(save, until: NSPredicate(format: "exists == false"))
        searchForCard()
        revealCard()

        tap("review.collection.edit", in: app)
        replace(backward, from: originalBack, with: cancelBack)
        tap("card.cancel", in: app)
        FixtureUI.wait(save, until: NSPredicate(format: "exists == false"))
        revealCard()
        tap("review.collection.edit", in: app)
        replace(backward, from: originalBack, with: editedBack)
        FixtureUI.tap(save, in: app)
        FixtureUI.wait(save, until: NSPredicate(format: "exists == false"))
        print("SPEAKLY_PARITY:review-saved")

        app.terminate()
        app.launch() // Same isolated directory, a fresh process.
        openFlashcards(app)
        searchForCard()
        revealCard()
        let savedBack = app.staticTexts[editedBack].firstMatch
        FixtureUI.read(savedBack, in: app, towardEnd: true)
        XCTAssertFalse(app.staticTexts[originalBack].exists)
        print("SPEAKLY_PARITY:review-restored")
        let confirmation = app.navigationBars["Delete flashcard"].firstMatch
        let visibleAction = NSPredicate(format: "exists == true AND enabled == true AND hittable == true")

        func openConfirmation() {
            tap("review.collection.delete", in: app)
            XCTAssertTrue(confirmation.waitForExistence(timeout: 6))
            let target = app.staticTexts["review.collection.deleteTarget"].firstMatch
            FixtureUI.wait(target, until: NSPredicate(format: "exists == true AND label == %@", front))
        }

        // A canceled confirmation keeps the same saved card and its edit.
        openConfirmation()
        let keep = confirmation.buttons["review.collection.keepCard"].firstMatch
        FixtureUI.wait(keep, until: visibleAction)
        keep.tap()
        FixtureUI.wait(confirmation, until: NSPredicate(format: "exists == false"))
        revealCard()
        FixtureUI.read(savedBack, in: app, towardEnd: true)

        openConfirmation()
        let remove = app.buttons["review.collection.confirmDelete"].firstMatch
        FixtureUI.wait(remove, until: visibleAction)
        remove.tap()
        FixtureUI.wait(confirmation, until: NSPredicate(format: "exists == false"))
        FixtureUI.read(app.staticTexts["review.collection.empty"].firstMatch, in: app, towardEnd: true)
        print("SPEAKLY_PARITY:review-confirmed")

        app.terminate()
        app.launch()
        openFlashcards(app)
        searchForCard()
        FixtureUI.read(app.staticTexts["review.collection.empty"].firstMatch, in: app, towardEnd: true)
        let fallback = app.staticTexts["review.front"].firstMatch
        FixtureUI.read(fallback, in: app, towardEnd: false)
        XCTAssertEqual(fallback.label, "Could I get an iced latte, please?")
        print("SPEAKLY_PARITY:review-absent")
    }

    func testReverseRecallRequiresExplicitGradeAndClearsTypedAnswer() {
        let app = launch()
        openFlashcards(app)
        let front = app.staticTexts["review.front"].firstMatch
        FixtureUI.read(front, in: app)
        let first = front.label
        XCTAssertEqual(first, "Could I get an iced latte, please?")
        FixtureUI.tap(app.segmentedControls.buttons["Type"].firstMatch, in: app)
        tap("review.reverse", in: app)
        FixtureUI.wait(front, until: NSPredicate(format: "exists == true AND label != %@", first))
        let prompt = front.label
        XCTAssertFalse(app.buttons["review.listen"].exists, "English audio would disclose the answer")
        XCTAssertFalse(app.buttons["review.grade.good"].exists)
        let entry = app.descendants(matching: .any).matching(identifier: "review.typed").firstMatch
        FixtureUI.tap(entry, in: app)
        entry.typeText("could i get an iced latte please")
        let dismiss = app.buttons["review.dismissKeyboard"].firstMatch
        if dismiss.waitForExistence(timeout: 2), dismiss.isHittable { dismiss.tap() }
        let check = app.buttons.matching(NSPredicate(
            format: "identifier == 'review.check' OR label == 'Check'"
        )).firstMatch
        FixtureUI.tap(check, in: app)
        let solution = app.staticTexts["review.solution"].firstMatch
        FixtureUI.read(solution, in: app)
        XCTAssertEqual(solution.label, first)
        let matched = app.staticTexts["review.match"].firstMatch
        FixtureUI.read(matched, in: app)
        XCTAssertEqual(matched.label, "Matches the suggested answer.")
        FixtureUI.read(front, in: app)
        XCTAssertEqual(front.label, prompt, "Text comparison alone must not advance the schedule")
        tap("review.grade.good", in: app)
        FixtureUI.wait(front, until: NSPredicate(format: "exists == true AND label != %@", prompt))
        FixtureUI.reach(entry, in: app)
        XCTAssertFalse((entry.value as? String ?? "").lowercased().contains("latte"))
        XCTAssertFalse(app.staticTexts["review.solution"].exists)
    }

    func testBookmarkOpensExactLineWithoutMovingLibrary() {
        let app = launch()
        let line = app.staticTexts["lesson.prompt"].firstMatch
        let first = line.label
        tap("lesson.next", in: app)
        FixtureUI.wait(line, until: NSPredicate(format: "exists == true AND label != %@ AND value == 'committed'", first))
        let second = line.label
        FixtureUI.bookmark(app)
        tab(2, in: app)
        let front = app.staticTexts["review.front"].firstMatch
        FixtureUI.wait(front, until: NSPredicate(format: "exists == true AND label == %@",
                                                "Quán có những cỡ nào ạ?"))
        XCTAssertFalse(app.staticTexts["review.solution"].exists)
        tap("review.source.0-1", in: app)
        let original = app.staticTexts["library.prompt"].firstMatch
        FixtureUI.wait(original, until: NSPredicate(format: "exists == true AND label == %@", second))
        tap("library.next", in: app)
        FixtureUI.wait(original, until: NSPredicate(format: "exists == true AND label != %@", second))
        tab(1, in: app)
        tap("library.lessons", in: app)
        tap("library.deck.topic:topic-0", in: app)
        FixtureUI.wait(original, until: NSPredicate(format: "exists == true AND label == %@", first))
    }

    func testReminderWaitsForProtectedPreviewAndEntersReview() {
        let app = launch(["-reviewFilesFixture", "-reminderFixture"])
        tab(2, in: app)
        tap("review.transfer.open", in: app)
        tap("review.transfer.import.study", in: app)
        tap("review.fixture.import.valid", in: app)
        let cancel = app.buttons["review.transfer.cancel"].firstMatch
        FixtureUI.reach(cancel, in: app)
        tap("review.fixture.tap", in: app)
        XCTAssertTrue(app.buttons["review.fixture.pending"].firstMatch.waitForExistence(timeout: 6))
        XCTAssertTrue(cancel.exists)
        FixtureUI.tap(cancel, in: app)
        let review = app.staticTexts["review.empty"].firstMatch
        XCTAssertTrue(review.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["review.fixture.pending"].exists)
        tap("review.transfer.open", in: app)
        // The pending tap was consumed once. A new one while idle can go
        // straight back to Review without destroying a preview.
        tap("review.fixture.tap", in: app)
        XCTAssertTrue(review.waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["review.fixture.tap"].exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        tap("settings.open", in: app)
        toggle("review.reminder.dueOnly", to: "1", in: app)
        FixtureUI.read(app.staticTexts["review.reminder.waiting"].firstMatch, in: app)
        toggle("review.reminder.dueOnly", to: "0", in: app)
        let scheduled = app.staticTexts["review.reminder.scheduled"].firstMatch
        FixtureUI.read(scheduled, in: app)
        XCTAssertEqual(scheduled.label, "Scheduled")
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }

    private func toggle(_ name: String, to value: String, in app: XCUIApplication) {
        let control = app.switches[name].firstMatch
        FixtureUI.reach(control, in: app)
        let child = control.switches.firstMatch
        if child.exists && child.isHittable { child.tap() } else { control.tap() }
        FixtureUI.wait(control, until: NSPredicate(format: "value == %@", value))
    }

    func testKeyRemovalRequiresConfirmationButDisablingDoesNot() {
        let app = launch(["-mockStudio", "-mockKeyRemoval"])
        tap("settings.open", in: app)
        tap("settings.ai", in: app)
        let key = app.buttons["ai.remove.0"].firstMatch
        FixtureUI.tap(key, in: app)
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 6))
        let cancel = alert.buttons["Cancel"].firstMatch
        FixtureUI.wait(cancel, until: NSPredicate(format: "exists == true AND hittable == true"))
        cancel.tap()
        FixtureUI.wait(alert, until: NSPredicate(format: "exists == false"))
        FixtureUI.reach(key, in: app)
        toggle("ai.enabled", to: "0", in: app)
        XCTAssertFalse(alert.exists)
        FixtureUI.reach(key, in: app)
        toggle("ai.enabled", to: "1", in: app)
        tap("ai.clear", in: app)
        XCTAssertTrue(alert.waitForExistence(timeout: 6))
        let remove = alert.buttons["Remove"].firstMatch
        FixtureUI.wait(remove, until: NSPredicate(format: "exists == true AND hittable == true"))
        remove.tap()
        FixtureUI.wait(alert, until: NSPredicate(format: "exists == false"))
        let enabled = app.switches["ai.enabled"].firstMatch
        FixtureUI.reach(enabled, in: app)
        FixtureUI.wait(enabled, until: NSPredicate(format: "value == '0'"))
        FixtureUI.reach(app.secureTextFields["ai.key"].firstMatch, in: app)
        XCTAssertFalse(key.exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
