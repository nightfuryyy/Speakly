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
        FixtureUI.tap(app.buttons["interview.customize"].firstMatch, in: app, towardEnd: true)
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
        FixtureUI.tap(app.buttons["interview.back"].firstMatch, in: app)
        answerExitPrompt(app, keep: true)
        XCTAssertEqual(question.label, initial)
        FixtureUI.tap(app.buttons["interview.back"].firstMatch, in: app)
        answerExitPrompt(app, keep: false)
        XCTAssertTrue(library.waitForExistence(timeout: 8))
        XCTAssertTrue(app.tabBars.buttons.element(boundBy: 1).isSelected)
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
                let done = app.buttons["Done"].firstMatch
                if done.exists && done.isHittable { done.tap() }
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

    func testTypedCriteriaRequirePreviewBeforeGeneratedRoundAndAdaptiveFollowUp() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-mockStudio", "-speakly.locale", "en"]
        app.launch()
        func node(_ id: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: id).firstMatch
        }
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 1), in: app)
        FixtureUI.tap(node("library.interview"), in: app, towardEnd: true)
        customize(app)
        FixtureUI.tap(node("interview.generate.open"), in: app, towardEnd: true)
        let preview = node("interview.generate.preview")
        FixtureUI.read(preview, in: app, towardEnd: true)
        XCTAssertFalse(preview.isEnabled)
        let role = node("interview.generate.role")
        FixtureUI.tap(role, in: app, towardEnd: false)
        role.typeText("Release engineer")
        FixtureUI.wait(role, until: NSPredicate(format: "exists == true AND value == %@", "Release engineer"))
        let reviewPage = app.navigationBars["Review before sending"].firstMatch
        let recipient = node("interview.generate.recipient")
        let disclosedRole = node("interview.generate.disclosed.role")
        let edit = app.buttons["interview.generate.edit"].firstMatch
        let send = app.buttons["interview.generate.send"].firstMatch
        func openDisclosure() {
            FixtureUI.tap(preview, in: app, towardEnd: true)
            XCTAssertTrue(reviewPage.waitForExistence(timeout: 8), "Preview must open the consent sheet")
            FixtureUI.read(recipient, in: app, towardEnd: false)
            XCTAssertEqual(recipient.label, "api.groq.com")
            FixtureUI.read(disclosedRole, in: app)
            XCTAssertEqual(disclosedRole.label, "Release engineer")
            XCTAssertFalse(node("interview.question").exists, "Preview must not start a generated interview")
        }
        // This is also the keyboard path. A learner can scroll to Preview
        // without first finding the accessory button or hardware keyboard.
        openDisclosure()
        FixtureUI.tap(edit, in: app, towardEnd: true)
        FixtureUI.wait(reviewPage, until: NSPredicate(format: "exists == false"))
        XCTAssertFalse(node("interview.question").exists)
        openDisclosure()
        FixtureUI.tap(send, in: app, towardEnd: true)
        let question = node("interview.question")
        FixtureUI.wait(question, until: NSPredicate(format: "exists == true AND label == %@", "Which release step 1 would you verify?"))
        let answer = node("interview.answer")
        FixtureUI.tap(answer, in: app, towardEnd: true)
        answer.typeText("I tested rollback.")
        let done = app.buttons["Done"].firstMatch
        if done.exists && done.isHittable { done.tap() }
        FixtureUI.tap(node("interview.review"), in: app, towardEnd: true)
        FixtureUI.tap(app.buttons["Send for review"].firstMatch, in: app)
        FixtureUI.tap(app.buttons["Answer follow-up"].firstMatch, in: app, towardEnd: true)
        FixtureUI.wait(question, until: NSPredicate(format: "exists == true AND label == %@", "How did you verify rollback?"))
        XCTAssertEqual(node("interview.counter").label, "Follow-up · 1/3")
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
