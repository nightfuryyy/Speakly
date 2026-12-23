import Foundation
import XCTest

@MainActor
final class InterviewBankTests: XCTestCase {
    private func answerExitPrompt(_ app: XCUIApplication, keep: Bool, file: StaticString = #filePath, line: UInt = #line) {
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

    private func customize(_ app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["interview.question"].waitForExistence(timeout: 8), "The first question is immediately available.")
        FixtureUI.tap(app.buttons["interview.customize"].firstMatch, in: app)
        answerExitPrompt(app, keep: false)
    }

    func testQuickInterviewBackReturnsToLibraryWithoutOpeningSetup() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en"]
        app.launch()
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 1), in: app)
        let library = app.descendants(matching: .any).matching(identifier: "library.interview").firstMatch
        FixtureUI.tap(library, in: app, towardEnd: true)
        let question = app.staticTexts["interview.question"].firstMatch
        XCTAssertTrue(question.waitForExistence(timeout: 8))
        let initial = question.label
        // Tapping the current tab again would drop the answers without asking.
        FixtureUI.wait(app.tabBars.firstMatch, until: NSPredicate(format: "exists == false OR hittable == false"))
        #if targetEnvironment(simulator)
        assertStudyPalette()
        #endif
        FixtureUI.tap(app.buttons["interview.back"].firstMatch, in: app)
        answerExitPrompt(app, keep: true)
        XCTAssertEqual(question.label, initial)
        FixtureUI.tap(app.buttons["interview.back"].firstMatch, in: app)
        answerExitPrompt(app, keep: false)
        XCTAssertTrue(library.waitForExistence(timeout: 8))
        // The tab bar is hidden during an interview and comes back with the Library.
        let tab = app.tabBars.buttons.element(boundBy: 1)
        XCTAssertTrue(tab.waitForExistence(timeout: 5))
        XCTAssertTrue(tab.isSelected)
        XCTAssertFalse(app.buttons["interview.start"].exists)
    }

    func testSoftwareInterviewCountsSkippedTurnsAndKeepsSummaryWhenExitIsCancelled() {
        continueAfterFailure = false
        executionTimeAllowance = 240
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en"]
        app.launch()
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 1), in: app)
        let library = app.descendants(matching: .any).matching(identifier: "library.interview").firstMatch
        FixtureUI.tap(library, in: app, towardEnd: true)
        customize(app)
        let track = app.descendants(matching: .any).matching(identifier: "interview.track").firstMatch
        FixtureUI.tap(track, in: app)
        let software = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Software engineering")).firstMatch
        FixtureUI.tap(software, in: app)
        FixtureUI.tap(app.buttons["interview.start"].firstMatch, in: app)

        let prompt = app.staticTexts["interview.question"].firstMatch
        let counter = app.staticTexts["interview.counter"].firstMatch
        let next = app.buttons["interview.next"].firstMatch
        let expected = [
            "Walk me through a software project you worked on. What did you own?",
            "What technical trade-off did you make on a recent project?",
            "How did you investigate a bug that was hard to reproduce?"
        ]
        for (i, question) in expected.enumerated() {
            FixtureUI.wait(prompt, until: NSPredicate(format: "exists == true AND label == %@", question))
            XCTAssertEqual(counter.label, "Question \(i + 1)/3")
            if i == 1 {
                let answer = app.descendants(matching: .any).matching(identifier: "interview.answer").firstMatch
                FixtureUI.tap(answer, in: app, towardEnd: true)
                answer.typeText("I chose caching.")
                finishTyping(in: app)
            }
            FixtureUI.reach(next, in: app, towardEnd: true)
            XCTAssertEqual(next.label, i == 1 ? "Next question" : "Skip this question")
            FixtureUI.tap(next, in: app, towardEnd: true)
        }
        let summary = app.staticTexts["interview.summary"].firstMatch
        FixtureUI.read(summary, in: app, towardEnd: false)
        XCTAssertEqual(summary.label, "Interview summary")
        XCTAssertTrue(app.staticTexts["Answered: 1/3"].exists)
        XCTAssertTrue(app.staticTexts["AI reviews: 0"].exists)
        #if targetEnvironment(simulator)
        assertStudyPalette()
        #endif
        let notes = app.buttons["interview.export"].firstMatch
        FixtureUI.reach(notes, in: app, towardEnd: true)
        XCTAssertTrue(notes.isEnabled, "Notes are available for an explicit export, not automatically shared")

        FixtureUI.tap(app.buttons["interview.back"].firstMatch, in: app)
        answerExitPrompt(app, keep: true)
        FixtureUI.read(summary, in: app, towardEnd: false)
        XCTAssertTrue(app.staticTexts["Answered: 1/3"].exists)
        let written = app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@", expected[1], "I chose caching."
        )).firstMatch
        FixtureUI.read(written, in: app, towardEnd: true)
        let skipped = app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@", expected[2], "Skipped"
        )).firstMatch
        FixtureUI.read(skipped, in: app, towardEnd: true)
    }

    private func finishTyping(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let keyboard = app.keyboards.firstMatch
        guard keyboard.exists else { return }
        FixtureUI.tap(app.buttons["interview.answer.done"].firstMatch, in: app, towardEnd: false, file: file, line: line)
        FixtureUI.wait(keyboard, until: NSPredicate(format: "exists == false"), file: file, line: line)
    }

    private func pinnedTap(_ control: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        // Pinned sheet actions must be hittable without scrolling or guessing
        // which keyboard accessory is active.
        FixtureUI.wait(control, until: NSPredicate(format: "exists == true AND enabled == true AND hittable == true"),
                       file: file, line: line)
        control.tap()
    }

    private var criteriaPage: String { "Create interview questions" }
    private var consentPage: String { "Review before sending" }

    private func enterTypedCriteria() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-mockStudio", "-speakly.locale", "en"]
        app.launch()
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 1), in: app)
        let library = app.descendants(matching: .any).matching(identifier: "library.interview").firstMatch
        FixtureUI.tap(library, in: app, towardEnd: true)
        customize(app)
        FixtureUI.tap(app.buttons["interview.generate.open"].firstMatch, in: app, towardEnd: true)
        XCTAssertTrue(app.navigationBars[criteriaPage].firstMatch.waitForExistence(timeout: 8))
        let preview = app.buttons["interview.generate.preview"].firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 8))
        XCTAssertFalse(preview.isEnabled)
        let role = app.descendants(matching: .any).matching(identifier: "interview.generate.role").firstMatch
        pinnedTap(role)
        role.typeText("Release engineer")
        return app
    }

    private func openDisclosure(_ app: XCUIApplication) {
        pinnedTap(app.buttons["interview.generate.preview"].firstMatch)
        XCTAssertTrue(app.navigationBars[consentPage].firstMatch.waitForExistence(timeout: 8))
        // Selectable text can have different UIKit node types; require the
        // exact stable identifiers and the displayed values.
        let recipient = app.descendants(matching: .any).matching(identifier: "interview.generate.recipient").firstMatch
        XCTAssertEqual(recipient.label, "api.groq.com")
        let disclosedRole = app.descendants(matching: .any).matching(identifier: "interview.generate.disclosed.role").firstMatch
        XCTAssertEqual(disclosedRole.label, "Release engineer")
        XCTAssertFalse(app.staticTexts["interview.question"].exists,
                       "Preview must not start a generated interview")
    }

    func testTypedCriteriaCanCancelDisclosureWithoutStartingInterview() {
        continueAfterFailure = false
        let app = enterTypedCriteria()
        openDisclosure(app)
        pinnedTap(app.buttons["interview.generate.edit"].firstMatch)
        XCTAssertTrue(app.navigationBars[criteriaPage].firstMatch.waitForExistence(timeout: 8))
        // No retyping. Returning to edit does not start the round, erase the
        // draft, or carry approval into the next disclosure.
        openDisclosure(app)
        pinnedTap(app.buttons["interview.generate.close"].firstMatch)
        FixtureUI.wait(app.navigationBars[consentPage].firstMatch, until: NSPredicate(format: "exists == false"))
        XCTAssertFalse(app.staticTexts["interview.question"].exists)
        FixtureUI.reach(app.buttons["interview.generate.open"].firstMatch, in: app, towardEnd: true)
    }

    func testTypedCriteriaRequirePreviewBeforeGeneratedRoundAndAdaptiveFollowUp() {
        continueAfterFailure = false
        let app = enterTypedCriteria()
        openDisclosure(app)
        print("SPEAKLY_PARITY:interview-preview")
        pinnedTap(app.buttons["interview.generate.send"].firstMatch)
        let question = app.staticTexts["interview.question"].firstMatch
        FixtureUI.wait(question, until: NSPredicate(format: "exists == true AND label == %@", "Which release step 1 would you verify?"))
        FixtureUI.wait(app.navigationBars[criteriaPage].firstMatch, until: NSPredicate(format: "exists == false"))
        print("SPEAKLY_PARITY:interview-start")
        let answer = app.descendants(matching: .any).matching(identifier: "interview.answer").firstMatch
        FixtureUI.tap(answer, in: app, towardEnd: true)
        answer.typeText("I tested rollback.")
        let expectedDraft = NSPredicate(format: "exists == true AND value == %@", "I tested rollback.")
        FixtureUI.wait(answer, until: expectedDraft)
        finishTyping(in: app)
        FixtureUI.wait(answer, until: expectedDraft)
        print("SPEAKLY_PARITY:interview-answer-ready")
        FixtureUI.tap(app.buttons["interview.review"].firstMatch, in: app, towardEnd: true)
        print("SPEAKLY_PARITY:interview-review-tap")
        let disclosure = app.staticTexts["interview.review.confirmation"].firstMatch
        FixtureUI.read(disclosure, in: app, towardEnd: true)
        XCTAssertEqual(disclosure.label, "Confirm typed review")
        XCTAssertEqual(app.staticTexts["interview.review.recipient"].firstMatch.label, "api.groq.com")
        XCTAssertEqual(app.staticTexts["interview.review.disclosed.question"].firstMatch.label,
                       "Which release step 1 would you verify?")
        XCTAssertEqual(app.staticTexts["interview.review.disclosed.answer"].firstMatch.label,
                       "I tested rollback.")
        XCTAssertFalse(app.staticTexts["You named the check."].exists, "Preview must not submit the answer")
        print("SPEAKLY_PARITY:interview-review-consent")
        FixtureUI.tap(app.buttons["interview.review.send"].firstMatch, in: app, towardEnd: true)
        print("SPEAKLY_PARITY:interview-review-sent")
        XCTAssertTrue(app.staticTexts["You named the check."].firstMatch.waitForExistence(timeout: 8))
        print("SPEAKLY_PARITY:interview-review")
        FixtureUI.tap(app.buttons["interview.review.followup"].firstMatch, in: app, towardEnd: true)
        FixtureUI.wait(question, until: NSPredicate(format: "exists == true AND label == %@", "How did you verify rollback?"))
        XCTAssertEqual(app.staticTexts["interview.counter"].firstMatch.label, "Follow-up · 1/3")
        print("SPEAKLY_PARITY:interview-followup")
    }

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
        customize(app)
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
        tap("interview.back")
        answerExitPrompt(app, keep: true)
        XCTAssertTrue(find("interview.question").waitForExistence(timeout: 5))
        XCTAssertEqual(find("interview.question").label, question)
        tap("interview.back")
        answerExitPrompt(app, keep: false)
        XCTAssertTrue(find("interview.start").waitForExistence(timeout: 5))
        XCTAssertFalse(find("interview.question").exists)
    }
}
