import XCTest

// Simulator navigation checks only. These never invoke audio, the mic,
// clipboard, an external provider or the user's real learning store.
@MainActor
final class LearningLibraryTests: XCTestCase {
    private func element(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(_ id: String, _ app: XCUIApplication) {
        let item = element(id, app)
        _ = item.waitForExistence(timeout: 2)
        for _ in 0..<3 {
            if item.exists && item.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(item.waitForExistence(timeout: 6), id)
        XCTAssertTrue(item.isHittable, id)
        item.tap()
    }

    private func choose(_ vi: String, _ en: String, in app: XCUIApplication) {
        let item = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ OR label == %@", vi, en)).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), en)
        item.tap()
    }

    private func open(_ vi: String? = nil, _ en: String? = nil) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString]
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
        XCTAssertTrue(element("library.next", app).isEnabled)
        XCTAssertFalse(element("library.audio.stop", app).exists)
    }

    func testReadingAllowsFullPassageAndReturnsToSentence() {
        let app = open("Đọc và hiểu", "Read & understand")
        tap("library.deck.passage:passage-0", app)
        let sentence = prompt(app)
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
        XCTAssertTrue(element("library.next", app).isEnabled)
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
