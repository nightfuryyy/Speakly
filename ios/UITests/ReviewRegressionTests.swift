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

    private let manualFront = "Orbit"
    private let originalBack = "Quay"
    private var visibleAction: NSPredicate {
        NSPredicate(format: "exists == true AND enabled == true AND hittable == true")
    }

    private func pressVisible(_ control: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.wait(control, until: visibleAction, file: file, line: line)
        control.tap()
    }

    private func manualField(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func manualEditor(_ app: XCUIApplication, file: StaticString = #filePath,
                              line: UInt = #line) -> XCUIElement {
        let toolbar = app.navigationBars["Flashcard"].firstMatch
        XCTAssertTrue(toolbar.waitForExistence(timeout: 6), file: file, line: line)
        return toolbar
    }

    private func addManualCard(_ app: XCUIApplication) {
        FixtureUI.tap(app.buttons["review.add"].firstMatch, in: app, towardEnd: true)
        let editor = manualEditor(app)
        let save = editor.buttons["card.save"].firstMatch
        FixtureUI.wait(save, until: NSPredicate(format: "exists == true AND enabled == false"))
        let front = manualField("card.front", in: app)
        FixtureUI.tap(front, in: app)
        front.typeText(manualFront)
        XCTAssertFalse(save.isEnabled, "One side is not a complete flashcard")
        let back = manualField("card.back", in: app)
        FixtureUI.tap(back, in: app)
        back.typeText(originalBack)
        pressVisible(save)
        FixtureUI.wait(editor, until: NSPredicate(format: "exists == false"))
        print("SPEAKLY_PARITY:review-created")
    }

    private func manualRow(_ app: XCUIApplication) -> XCUIElement {
        // The recall prompt can also say Orbit. Only the collection's
        // exact, identifiable row may expose edit or delete actions.
        app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND label == %@", "review.collection.row.", manualFront
        )).firstMatch
    }

    private func showManualCard(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        // Personal cards precede starter cards in a fresh collection. Open
        // the only manually added row directly; no second trip to search.
        let row = manualRow(app)
        FixtureUI.reach(row, in: app, file: file, line: line)
        let state = row.value as? String
        if state != "Expanded" {
            XCTAssertEqual(state, "Collapsed", file: file, line: line)
            row.tap()
            FixtureUI.wait(row, until: NSPredicate(format: "exists == true AND value == %@", "Expanded"),
                           file: file, line: line)
        }
    }

    private func replaceBack(_ new: String, app: XCUIApplication,
                             file: StaticString = #filePath, line: UInt = #line) {
        let field = manualField("card.back", in: app)
        FixtureUI.reach(field, in: app, file: file, line: line)
        XCTAssertEqual(field.value as? String, originalBack, file: file, line: line)
        // Tap after the short word in the native multiline field. Send a
        // single ordered edit instead of two keyboard automation commands.
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: originalBack.utf16.count) + new)
        FixtureUI.wait(field, until: NSPredicate(format: "exists == true AND value == %@", new), file: file, line: line)
    }

    func testManualFlashcardEditsCommitOnlyOnSaveAcrossRelaunch() {
        let app = launch()
        openFlashcards(app)
        addManualCard(app)
        showManualCard(app)

        let edit = app.buttons["review.collection.edit"].firstMatch
        FixtureUI.tap(edit, in: app, towardEnd: true)
        let editor = manualEditor(app)
        replaceBack("Bay", app: app)
        pressVisible(editor.buttons["card.cancel"].firstMatch)
        FixtureUI.wait(editor, until: NSPredicate(format: "exists == false"))

        // Reopen the same card. The editor must still contain Quay, not
        // the discarded draft. Commit a different value before relaunch.
        showManualCard(app)
        FixtureUI.tap(edit, in: app, towardEnd: true)
        replaceBack("Dock", app: app)
        pressVisible(editor.buttons["card.save"].firstMatch)
        FixtureUI.wait(editor, until: NSPredicate(format: "exists == false"))

        print("SPEAKLY_PARITY:review-saved")
        app.terminate()
        app.launch() // Same isolated fixture directory and a fresh app process.
        openFlashcards(app)
        showManualCard(app)
        FixtureUI.read(app.staticTexts["Dock"].firstMatch, in: app, towardEnd: true)
        XCTAssertFalse(app.staticTexts[originalBack].exists)
        XCTAssertFalse(app.staticTexts["Bay"].exists)
        print("SPEAKLY_PARITY:review-restored")
    }

    func testManualFlashcardDeletionRequiresConfirmationAndSurvivesRelaunch() {
        let app = launch()
        openFlashcards(app)
        addManualCard(app)
        showManualCard(app)
        // Exercise Keep on a card whose back was actually changed and
        // committed, not merely on the original freshly created card.
        FixtureUI.tap(app.buttons["review.collection.edit"].firstMatch, in: app, towardEnd: true)
        let editor = manualEditor(app)
        replaceBack("Dock", app: app)
        pressVisible(editor.buttons["card.save"].firstMatch)
        FixtureUI.wait(editor, until: NSPredicate(format: "exists == false"))
        showManualCard(app)

        let confirmation = app.navigationBars["Delete flashcard"].firstMatch
        let delete = app.buttons["review.collection.delete"].firstMatch
        let target = manualField("review.collection.deleteTarget", in: app)
        func openConfirmation(file: StaticString = #filePath, line: UInt = #line) {
            FixtureUI.tap(delete, in: app, towardEnd: true, file: file, line: line)
            XCTAssertTrue(confirmation.waitForExistence(timeout: 6), file: file, line: line)
            FixtureUI.wait(target, until: NSPredicate(format: "exists == true AND label == %@", manualFront),
                           file: file, line: line)
        }

        openConfirmation()
        pressVisible(confirmation.buttons["review.collection.keepCard"].firstMatch)
        FixtureUI.wait(confirmation, until: NSPredicate(format: "exists == false"))
        showManualCard(app)
        FixtureUI.read(app.staticTexts["Dock"].firstMatch, in: app, towardEnd: true)
        XCTAssertFalse(app.staticTexts[originalBack].exists)

        openConfirmation()
        pressVisible(app.buttons["review.collection.confirmDelete"].firstMatch)
        FixtureUI.wait(confirmation, until: NSPredicate(format: "exists == false"))
        FixtureUI.wait(manualRow(app), until: NSPredicate(format: "exists == false"))
        print("SPEAKLY_PARITY:review-confirmed")

        app.terminate()
        app.launch()
        openFlashcards(app)
        let fallback = app.staticTexts["review.front"].firstMatch
        FixtureUI.read(fallback, in: app)
        XCTAssertEqual(fallback.label, "Could I get an iced latte, please?")

        // Inspect the actual search on a fresh process, including the
        // settled exact missing result rather than merely an offscreen row.
        let search = app.textFields["review.collection.search"].firstMatch
        FixtureUI.tap(search, in: app, towardEnd: true)
        search.typeText(manualFront + "\n")
        FixtureUI.wait(search, until: NSPredicate(format: "exists == true AND value == %@", manualFront))
        FixtureUI.wait(app.keyboards.firstMatch, until: NSPredicate(format: "exists == false"))
        let empty = app.staticTexts["review.collection.empty"].firstMatch
        FixtureUI.read(empty, in: app, towardEnd: true)
        XCTAssertEqual(empty.label, "No matches.")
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
        // "Forget all keys" is the last row; the switch is above it.
        FixtureUI.reach(enabled, in: app, towardEnd: false)
        FixtureUI.wait(enabled, until: NSPredicate(format: "value == '0'"))
        FixtureUI.reach(app.secureTextFields["ai.key"].firstMatch, in: app)
        XCTAssertFalse(key.exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
