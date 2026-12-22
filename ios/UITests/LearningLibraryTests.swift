import Foundation
import XCTest

// Simulator navigation and learning checks. The routine test uses TestAudio
// rather than the microphone or a real speaker, and no personal data.
@MainActor
final class LearningLibraryTests: XCTestCase {
    private func element(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(_ id: String, _ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.tap(element(id, app), in: app, file: file, line: line)
    }

    private func choose(_ vi: String, _ en: String, in app: XCUIApplication) {
        let item = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ OR label == %@", vi, en)).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), en)
        item.tap()
    }

    private func open(_ vi: String? = nil, _ en: String? = nil, args: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString] + args
        app.launch()
        let tab = app.tabBars.buttons.element(boundBy: 1)
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        tab.tap()
        tap("library.lessons", app)
        XCTAssertTrue(element("library.kind", app).waitForExistence(timeout: 8))
        if let vi, let en {
            tap("library.kind", app)
            choose(vi, en, in: app)
        }
        return app
    }

    private func prompt(_ app: XCUIApplication) -> String {
        let item = element("library.prompt", app)
        XCTAssertTrue(item.waitForExistence(timeout: 6))
        return item.label
    }

    func testTypedReplySurvivesATabSwitch() {
        let app = open("Hỏi đáp theo chủ đề", "Quick replies", args: ["-speakly.locale", "en"])
        tap("library.deck.reply:topic:topic-0", app)
        let reply = element("library.input", app)
        FixtureUI.tap(reply, in: app)
        reply.typeText("Yes please.")
        let done = app.buttons["library.input.done"].firstMatch
        FixtureUI.wait(done, until: NSPredicate(format: "exists == true AND hittable == true"))
        done.tap()
        FixtureUI.wait(app.keyboards.firstMatch, until: NSPredicate(format: "exists == false"))
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 2), in: app)
        XCTAssertTrue(element("review.home.title", app).waitForExistence(timeout: 8))
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 1), in: app)
        FixtureUI.reach(reply, in: app)
        XCTAssertEqual(reply.value as? String, "Yes please.")
    }

    func testQuickReplyRehydratesAnEditableTranscriptWithoutScoringTheQuestion() {
        let app = open("Hỏi đáp theo chủ đề", "Quick replies", args: ["-exerciseRoutineAudio", "-localSpeechFixture", "-speakly.locale", "en"])
        tap("library.deck.reply:topic:topic-0", app)
        tap("library.audio.record", app)
        tap("library.audio.stop", app)
        tap("compare.transcribe", app)
        let draft = element("compare.draft", app)
        FixtureUI.wait(draft, until: NSPredicate(format: "exists == true AND value == %@", "My own answer."))
        XCTAssertFalse(element("compare.score", app).exists)
        XCTAssertFalse(element("compare.check", app).exists)
        tap("compare.section", app)
        tap("library.audio.replay", app)
        tap("compare.reopen", app)
        XCTAssertEqual(draft.value as? String, "My own answer.")
    }

    func testTopicMovesBetweenCardsAndBackWithoutAudio() {
        let app = open()
        tap("library.deck.topic:topic-0", app)
        let first = prompt(app)
        // A prior Simulator run may have left this deck at a later step.
        let backwards = element("library.previous", app).exists
        tap(backwards ? "library.previous" : "library.next", app)
        XCTAssertNotEqual(first, prompt(app))
        XCTAssertFalse(element("library.audio.replay", app).exists)
        tap(backwards ? "library.next" : "library.previous", app)
        XCTAssertEqual(first, prompt(app))
    }

    func testQuickReplyRevealsModelWithoutStartingMic() {
        let app = open("Hỏi đáp theo chủ đề", "Quick replies")
        tap("library.deck.reply:topic:topic-0", app)
        XCTAssertFalse(prompt(app).isEmpty)
        XCTAssertTrue(element("library.next", app).waitForExistence(timeout: 5))
        XCTAssertFalse(element("library.next", app).isEnabled)
        tap("library.hint", app)
        FixtureUI.wait(element("library.next", app), until: NSPredicate(format: "exists == true AND enabled == true"))
        XCTAssertFalse(element("library.audio.stop", app).exists)
    }

    func testReadingAllowsFullPassageAndReturnsToSentence() {
        let app = open("Đọc và hiểu", "Read & understand")
        tap("library.deck.passage:passage-0", app)
        let sentence = prompt(app)
        #if targetEnvironment(simulator)
        assertStudyPalette()
        #endif
        tap("library.whole", app)
        XCTAssertTrue(element("library.draft.close", app).waitForExistence(timeout: 6))
        XCTAssertTrue(prompt(app).contains(sentence))
        XCTAssertNotEqual(sentence, prompt(app))
        tap("library.draft.close", app)
        XCTAssertTrue(element("library.whole", app).waitForExistence(timeout: 6))
        XCTAssertEqual(sentence, prompt(app))
    }

    func testSpeakingStarterIsSeparateFromModelAnswer() {
        let app = open("Luyện trả lời", "Speaking prompts")
        tap("library.deck.lesson:work0", app)
        XCTAssertFalse(prompt(app).isEmpty)
        tap("library.hint", app)
        XCTAssertTrue(element("library.next", app).waitForExistence(timeout: 5))
        XCTAssertFalse(element("library.next", app).isEnabled)
        tap("library.hint", app)
        FixtureUI.wait(element("library.next", app), until: NSPredicate(format: "exists == true AND enabled == true"))
    }

    func testVocabularyDoesNotLeakAnswerUntilReveal() {
        let app = open("Từ vựng công việc", "Work vocabulary")
        tap("library.deck.vocabulary:intro", app)
        XCTAssertTrue(element("library.input", app).waitForExistence(timeout: 6))
        XCTAssertFalse(element("library.prompt", app).exists)
        XCTAssertFalse(element("library.audio.play", app).exists)
        choose("Xem đáp án", "Reveal answer", in: app)
        XCTAssertFalse(prompt(app).isEmpty)
        XCTAssertTrue(element("library.audio.play", app).exists)
    }

    func testScriptedRoleplayAndEmptyDraftGuard() {
        let app = open("Hội thoại theo vai", "Guided roleplay")
        tap("library.draft.new", app)
        let start = element("library.draft.start", app)
        XCTAssertTrue(start.waitForExistence(timeout: 6))
        XCTAssertFalse(start.isEnabled)
        tap("library.draft.close", app)
        XCTAssertTrue(element("library.draft.new", app).waitForExistence(timeout: 6))
        tap("library.deck.roleplay:cafe", app)
        XCTAssertFalse(prompt(app).isEmpty)
        XCTAssertTrue(element("library.hint", app).exists)
        XCTAssertTrue(element("library.next", app).waitForExistence(timeout: 5))
        XCTAssertFalse(element("library.next", app).isEnabled)
    }

    func testFiveMinutePracticeFinishesAndRestoresTheScheduledReview() throws {
        continueAfterFailure = false
        executionTimeAllowance = 240
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString,
                               "-speakly.locale", "en", "-exerciseRoutineAudio"]
        app.launch()

        func button(_ id: String) -> XCUIElement { app.buttons[id].firstMatch }
        func activate(_ id: String, towardEnd: Bool? = nil, file: StaticString = #filePath, line: UInt = #line) {
            FixtureUI.tap(button(id), in: app, towardEnd: towardEnd, file: file, line: line)
        }
        func reminders() {
            activate("settings.open")
            FixtureUI.reach(app.switches["review.reminder.enabled"].firstMatch, in: app)
        }
        func enable(_ id: String) {
            let item = app.switches[id].firstMatch
            FixtureUI.reach(item, in: app)
            XCTAssertEqual(item.value as? String, "0")
            let child = item.switches.firstMatch
            if child.exists && child.isHittable { child.tap() } else { item.tap() }
            FixtureUI.wait(item, until: NSPredicate(format: "exists == true AND value == '1'"))
        }
        func openRoutines() {
            FixtureUI.tap(app.tabBars.buttons.element(boundBy: 1), in: app)
            tap("library.lessons", app)
            tap("library.kind", app)
            choose("Buổi 5 phút", "Five-minute practice", in: app)
        }
        func tomorrow() throws -> String {
            let calendar = Calendar(identifier: .gregorian)
            let next = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: Date()))
            let parts = calendar.dateComponents([.year, .month, .day], from: next)
            let year = try XCTUnwrap(parts.year)
            let month = try XCTUnwrap(parts.month)
            let day = try XCTUnwrap(parts.day)
            return String(format: "%04d-%02d-%02d", year, month, day)
        }

        reminders()
        enable("review.reminder.dueOnly")
        XCTAssertEqual(app.switches["review.reminder.enabled"].firstMatch.value as? String, "0")
        enable("review.reminder.enabled")
        FixtureUI.read(app.staticTexts["review.reminder.waiting"].firstMatch, in: app)
        FixtureUI.tap(app.navigationBars.buttons["Done"].firstMatch, in: app)

        openRoutines()
        let deck = element("library.deck.routine:work0#1", app)
        FixtureUI.tap(deck, in: app, towardEnd: true)
        let step = app.staticTexts["library.counter"].firstMatch
        let next = button("library.next")
        FixtureUI.read(step, in: app)
        XCTAssertEqual(step.label, "Step 1 of 4")
        FixtureUI.read(next, in: app, towardEnd: true)
        XCTAssertFalse(next.isEnabled)
        activate("library.audio.play", towardEnd: false)
        FixtureUI.tap(next, in: app, towardEnd: true)
        FixtureUI.wait(step, until: NSPredicate(format: "exists == true AND label == %@", "Step 2 of 4"))
        FixtureUI.read(next, in: app, towardEnd: true)
        XCTAssertFalse(next.isEnabled, "Advancing must not inherit an earlier take")
        activate("library.audio.record", towardEnd: false)
        activate("library.audio.stop", towardEnd: true)
        activate("library.audio.replay", towardEnd: true)
        FixtureUI.tap(next, in: app, towardEnd: true)
        FixtureUI.wait(step, until: NSPredicate(format: "exists == true AND label == %@", "Step 3 of 4"))
        FixtureUI.read(next, in: app, towardEnd: true)
        XCTAssertFalse(next.isEnabled)
        let reply = element("library.input", app)
        FixtureUI.tap(reply, in: app, towardEnd: false)
        reply.typeText("Yes, I can.")
        let doneTyping = button("Done")
        if doneTyping.exists && doneTyping.isHittable { doneTyping.tap() }
        FixtureUI.tap(next, in: app, towardEnd: true)
        FixtureUI.wait(step, until: NSPredicate(format: "exists == true AND label == %@", "Step 4 of 4"))
        let preferredDay = try tomorrow()
        let schedule = button("library.schedule")
        FixtureUI.reach(schedule, in: app)
        XCTAssertEqual(schedule.label, "Review tomorrow")
        FixtureUI.tap(schedule, in: app)
        FixtureUI.read(element("library.completed", app), in: app)
        let latestDay = try tomorrow()
        let nextDay = app.staticTexts.matching(NSPredicate(
            format: "label == %@ OR label == %@", "Next review: " + preferredDay, "Next review: " + latestDay
        )).firstMatch
        FixtureUI.read(nextDay, in: app)
        #if targetEnvironment(simulator)
        assertStudyPalette()
        #endif
        let savedDay = String(nextDay.label.suffix(10))

        // The test notification adapter is in memory. 'Scheduled' only
        // occurs after the real routine date is saved and observed.
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 0), in: app)
        reminders()
        FixtureUI.read(app.staticTexts["review.reminder.scheduled"].firstMatch, in: app)
        XCTAssertFalse(app.staticTexts["review.reminder.waiting"].exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)

        app.terminate()
        app.launch()
        openRoutines()
        FixtureUI.reach(deck, in: app, towardEnd: true)
        XCTAssertTrue(deck.label.contains("Review on " + savedDay))
        XCTAssertTrue(deck.label.contains("Completed"))
    }

    func testRoutineRequiresListeningBeforeAdvancing() {
        let app = open("Buổi 5 phút", "Five-minute practice")
        tap("library.deck.routine:work0#1", app)
        XCTAssertFalse(prompt(app).isEmpty)
        XCTAssertTrue(element("library.audio.play", app).waitForExistence(timeout: 6))
        XCTAssertFalse(element("library.audio.record", app).exists)
        XCTAssertTrue(element("library.next", app).waitForExistence(timeout: 5))
        XCTAssertFalse(element("library.next", app).isEnabled)
    }
}
