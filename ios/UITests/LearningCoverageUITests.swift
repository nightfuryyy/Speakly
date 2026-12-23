#if targetEnvironment(simulator)
import Foundation
import XCTest

/// Workflow checks on the integrated app in Simulator. No mic, provider,
/// Files picker, media link or OS notification is started by these tests.
@MainActor
final class LearningCoverageUITests: XCTestCase {
    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en"]
        app.launch()
        FixtureUI.reach(app.staticTexts["lesson.prompt"].firstMatch, in: app)
        return app
    }

    private func element(_ id: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func tap(_ id: String, in app: XCUIApplication,
                     file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.tap(element(id, in: app), in: app, file: file, line: line)
    }

    private func tab(_ number: Int, in app: XCUIApplication) {
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: number), in: app)
    }

    // Locate text by identity, not by a hit point. Read-only labels don't
    // need to be tappable. After grading/reset the target may be on a
    // unmaterialized row; pick the direction from the known starting row.
    private func read(_ text: XCUIElement, in app: XCUIApplication, towardTop: Bool,
                      file: StaticString = #filePath, line: UInt = #line) {
        if text.waitForExistence(timeout: 2) { return }
        let collection = app.collectionViews.firstMatch
        let surface = collection.exists ? collection : app
        for _ in 0..<8 {
            if towardTop { surface.swipeDown() } else { surface.swipeUp() }
            if text.exists { return }
        }
        XCTFail("Expected text did not appear in the list", file: file, line: line)
    }

    // SwiftUI picker choices and navigation buttons already know their own
    // scroll/overlay contexts. Polling isHittable on a live UIKit menu can
    // fail to resolve a snapshot before the transition has settled.
    private func activate(_ control: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(control.waitForExistence(timeout: 8), file: file, line: line)
        FixtureUI.wait(control, until: NSPredicate(format: "exists == true AND enabled == true"),
                       file: file, line: line)
        control.tap()
    }

    private func toggle(_ id: String, to value: String, in app: XCUIApplication) {
        let control = app.switches[id].firstMatch
        FixtureUI.reach(control, in: app)
        if control.value as? String != value {
            let child = control.switches.firstMatch
            if child.exists && child.isHittable { child.tap() } else { control.tap() }
            FixtureUI.wait(control, until: NSPredicate(format: "value == %@", value))
        }
    }

    func testDueOnlyChangesAfterARealLocalGradeWithoutAlert() {
        let app = launch()
        tap("settings.open", in: app)
        let reminder = app.switches["review.reminder.enabled"].firstMatch
        FixtureUI.reach(reminder, in: app)
        XCTAssertEqual(reminder.value as? String, "0")

        toggle("review.reminder.dueOnly", to: "1", in: app)
        XCTAssertEqual(reminder.value as? String, "0", "Editing the mode must not enable notifications")
        toggle("review.reminder.enabled", to: "1", in: app)
        FixtureUI.reach(element("review.reminder.waiting", in: app), in: app)
        XCTAssertFalse(element("review.reminder.scheduled", in: app).exists)
        FixtureUI.tap(app.navigationBars.buttons["Done"].firstMatch, in: app)

        tab(2, in: app)
        tap("review.startFlashcards", in: app)
        let front = app.staticTexts["review.front"].firstMatch
        FixtureUI.read(front, in: app)
        let first = front.label
        tap("review.reveal", in: app)
        tap("review.grade.good", in: app)
        FixtureUI.wait(front, until: NSPredicate(format: "exists == true AND label != %@", first))

        tap("settings.open", in: app)
        FixtureUI.reach(reminder, in: app)
        let scheduled = app.staticTexts["review.reminder.scheduled"].firstMatch
        read(scheduled, in: app, towardTop: false)
        XCTAssertEqual(scheduled.label, "Scheduled")
        XCTAssertFalse(element("review.reminder.waiting", in: app).exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        toggle("review.reminder.enabled", to: "0", in: app)
        FixtureUI.wait(scheduled, until: NSPredicate(format: "exists == false"))
        let dueOnly = app.switches["review.reminder.dueOnly"].firstMatch
        XCTAssertTrue(dueOnly.waitForExistence(timeout: 5))
        XCTAssertEqual(dueOnly.value as? String, "1")
    }

    func testFilmChangesCueWithoutMixingItsTranscriptOrTranslation() {
        let app = launch()
        tab(1, in: app)
        tap("library.media", in: app)
        tap("media.films", in: app)
        tap("media.film.choose", in: app)
        FixtureUI.tap(app.buttons["His Girl Friday"].firstMatch, in: app)
        let first = app.staticTexts["Well, would you mind if I sat down?"].firstMatch
        FixtureUI.reach(first, in: app)
        assertStudyPalette()
        let previous = app.buttons["Previous line"].firstMatch
        FixtureUI.reach(previous, in: app)
        XCTAssertFalse(previous.isEnabled)
        let firstAudio = app.buttons["media.play.films:0-0"].firstMatch
        FixtureUI.reach(firstAudio, in: app)
        XCTAssertEqual(firstAudio.label, "Read this line aloud")
        XCTAssertGreaterThanOrEqual(firstAudio.frame.height, 44)
        tap("media.film.next", in: app)
        let second = app.staticTexts["I heard you the first time."].firstMatch
        FixtureUI.reach(second, in: app)
        XCTAssertFalse(first.exists)
        XCTAssertFalse(firstAudio.exists)

        toggle("English transcript", to: "0", in: app)
        let translated = app.staticTexts["Tôi nghe thấy ngay từ lần đầu rồi."].firstMatch
        FixtureUI.reach(translated, in: app)
        XCTAssertFalse(second.exists)
        XCTAssertTrue(app.buttons["media.play.films:0-1"].exists)
        toggle("English transcript", to: "1", in: app)
        FixtureUI.reach(second, in: app)
        FixtureUI.tap(previous, in: app)
        FixtureUI.reach(first, in: app)
    }

    private func gradeDictationWithKeyboard(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let grade = app.buttons["media.dictation.keyboardCheck"].firstMatch
        FixtureUI.wait(grade, until: NSPredicate(format: "exists == true AND enabled == true"), file: file, line: line)
        grade.tap()
        FixtureUI.wait(app.keyboards.firstMatch, until: NSPredicate(format: "exists == false"), file: file, line: line)
    }

    func testFilmDictationOpensSelectedCueAndReturnsToSameFilmLine() {
        let app = launch()
        tab(1, in: app)
        tap("library.nav.films", in: app)
        tap("media.film.choose", in: app)
        FixtureUI.tap(app.buttons["His Girl Friday"].firstMatch, in: app)
        tap("media.film.next", in: app)
        let second = app.staticTexts["I heard you the first time."].firstMatch
        FixtureUI.read(second, in: app)
        tap("media.film.dictate", in: app)
        FixtureUI.reach(element("media.dictation.hint", in: app), in: app)
        let answer = element("media.dictation.answer", in: app)
        FixtureUI.tap(answer, in: app)
        answer.typeText("I heard you the first time")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 6))
        XCTAssertTrue(app.buttons["media.dictation.keyboardListen"].exists)
        gradeDictationWithKeyboard(in: app)
        let result = element("media.dictation.score", in: app)
        FixtureUI.read(result, in: app)
        XCTAssertEqual(result.label, "Text match: 100%")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        FixtureUI.read(second, in: app)
    }

    func testFilmDictationCanBeFilledByTappingWordsWithoutAKeyboard() {
        let app = launch()
        tab(1, in: app)
        tap("library.nav.films", in: app)
        tap("media.film.choose", in: app)
        FixtureUI.tap(app.buttons["His Girl Friday"].firstMatch, in: app)
        tap("media.film.next", in: app)
        tap("media.film.dictate", in: app)
        // "I heard you the first time": the longer words become gaps 1 and 2.
        let mode = app.segmentedControls["media.dictation.mode"].firstMatch
        FixtureUI.reach(mode, in: app)
        mode.buttons["Fill the gaps"].tap()
        let check = app.buttons["dictation.blanks.check"].firstMatch
        FixtureUI.reach(check, in: app)
        XCTAssertFalse(check.isEnabled)
        for word in ["heard", "first"] { FixtureUI.tap(app.buttons[word].firstMatch, in: app) }
        FixtureUI.tap(check, in: app)
        let result = app.staticTexts["dictation.blanks.result"].firstMatch
        FixtureUI.wait(result, until: NSPredicate(format: "exists == true AND label == %@", "All 2 words right."))
        XCTAssertFalse(app.keyboards.firstMatch.exists)
        // Tapping words is practice only: it adds no score to the history.
        XCTAssertFalse(app.staticTexts["media.dictation.history"].firstMatch.exists)
        FixtureUI.reach(mode, in: app, towardEnd: false)
        mode.buttons["Type it all"].tap()
        FixtureUI.reach(element("media.dictation.answer", in: app), in: app)
    }

    func testContextualFilmErrorClearsTheReviewDueCountWhenRetriedExactly() {
        // Two graded dictation rounds across two tabs; use the 4-minute cap like other multi-step cases.
        executionTimeAllowance = 240
        let app = launch()
        tab(1, in: app); tap("library.nav.films", in: app)
        tap("media.film.choose", in: app)
        FixtureUI.tap(app.buttons["His Girl Friday"].firstMatch, in: app)
        tap("media.film.next", in: app); tap("media.film.dictate", in: app)
        let answer = element("media.dictation.answer", in: app)
        FixtureUI.tap(answer, in: app); answer.typeText("different")
        gradeDictationWithKeyboard(in: app)
        let history = app.staticTexts["media.dictation.history"].firstMatch
        FixtureUI.wait(history, until: NSPredicate(format: "exists == true AND label == %@", "Average 0% · 1 attempt"))
        FixtureUI.read(history, in: app)
        tab(2, in: app)
        let due = element("review.openDictation", in: app)
        FixtureUI.reach(due, in: app)
        XCTAssertTrue(due.label.hasSuffix("1"))
        FixtureUI.tap(due, in: app)
        tap("media.dictation.retry.films:0-1", in: app)
        FixtureUI.tap(answer, in: app); answer.typeText("I heard you the first time.")
        gradeDictationWithKeyboard(in: app)
        FixtureUI.read(element("media.dictation.mastered", in: app), in: app)
        FixtureUI.wait(history, until: NSPredicate(format: "exists == true AND label == %@", "Average 50% · 2 attempts"))
        FixtureUI.wait(element("media.dictation.retry.films:0-1", in: app), until: NSPredicate(format: "exists == false"))
        FixtureUI.tap(app.navigationBars.buttons["Done"].firstMatch, in: app)
        FixtureUI.wait(due, until: NSPredicate(format: "exists == false"))
    }

    func testSongClozeExplainsMistakesAndResetKeepsTheSameSong() {
        let app = launch()
        tab(1, in: app)
        tap("library.media", in: app)
        tap("media.songs", in: app)
        tap("media.song.choose", in: app)
        FixtureUI.tap(app.buttons["Two Cups of Tea"].firstMatch, in: app)
        let full = app.staticTexts["Can we get two cups of tea?"].firstMatch
        FixtureUI.reach(full, in: app)
        FixtureUI.reach(app.buttons["media.play.two-cups-of-tea.all"].firstMatch, in: app)
        FixtureUI.reach(app.buttons["media.play.two-cups-of-tea.speech"].firstMatch, in: app)

        tap("media.song.mode", in: app)
        FixtureUI.tap(app.buttons["Fill the gap"].firstMatch, in: app)
        let blank = app.staticTexts["Can we get two _____ of tea?"].firstMatch
        FixtureUI.reach(blank, in: app)
        XCTAssertFalse(full.exists)
        FixtureUI.tap(app.buttons["bags"].firstMatch, in: app)
        FixtureUI.reach(app.staticTexts["Not quite. Try again."].firstMatch, in: app)
        FixtureUI.tap(app.buttons["cups"].firstMatch, in: app)
        FixtureUI.reach(app.staticTexts["Correct."].firstMatch, in: app)
        let score = app.staticTexts["media.song.score"].firstMatch
        FixtureUI.reach(score, in: app)
        XCTAssertEqual(score.label, "Correct: 1/3")
        FixtureUI.tap(app.buttons["Try again"].firstMatch, in: app)
        FixtureUI.wait(score, until: NSPredicate(format: "exists == true AND label == 'Correct: 0/3'"))
        read(blank, in: app, towardTop: true)
        XCTAssertFalse(full.exists, "Reset shows the masked lyric again instead of leaving the previous answer")
        XCTAssertFalse(app.staticTexts["Correct."].exists)
    }

    func testSongPhrasePrefillsFlashcardFromLibraryShortcut() {
        let app = launch()
        tab(1, in: app)
        tap("library.home.songs", in: app)
        tap("media.song.choose", in: app)
        FixtureUI.tap(app.buttons["Two Cups of Tea"].firstMatch, in: app)
        // Useful phrases follow every lyric line.
        FixtureUI.tap(element("media.song.card.0", in: app), in: app, towardEnd: true)

        let front = element("card.front", in: app)
        FixtureUI.reach(front, in: app)
        XCTAssertEqual(front.value as? String, "Can we get ...?")
        XCTAssertEqual(element("card.back", in: app).value as? String, "Cho bọn mình gọi ... nhé.")
        XCTAssertEqual(element("card.example", in: app).value as? String, "Can we get two cups of tea?")
        tap("card.cancel", in: app)
        FixtureUI.wait(front, until: NSPredicate(format: "exists == false"))
    }

    func testCaptionsEntryIsSeparateFromStartingTheYouTubePlayer() {
        let app = launch()
        tab(1, in: app)
        tap("library.youtube", in: app)
        let address = app.textFields["youtube.address"].firstMatch
        FixtureUI.tap(address, in: app)
        address.typeText("bad")
        FixtureUI.reach(app.staticTexts["youtube.invalid"].firstMatch, in: app)
        XCTAssertFalse(app.buttons["youtube.load"].exists)
        FixtureUI.tap(address, in: app)
        address.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 3))
        address.typeText("https://youtu.be/AyS3gDFheVI?t=102s")
        tap("youtube.captions.open", in: app)
        let choose = app.buttons["youtube.captions.choose"].firstMatch
        FixtureUI.reach(choose, in: app)
        XCTAssertEqual(choose.label, "Choose caption file")
        XCTAssertGreaterThanOrEqual(choose.frame.height, 44)
        XCTAssertFalse(app.buttons["youtube.close"].exists, "No player or network should be started here")
        XCTAssertFalse(app.buttons["youtube.captions.seek"].exists)
        FixtureUI.reach(app.buttons["youtube.load"].firstMatch, in: app)

        FixtureUI.tap(app.buttons["Close captions"].firstMatch, in: app)
        FixtureUI.wait(choose, until: NSPredicate(format: "exists == false"))
        FixtureUI.reach(app.buttons["youtube.captions.open"].firstMatch, in: app)
        XCTAssertFalse(app.buttons["youtube.close"].exists)
    }

    func testReadingDraftCannotReplaceTheBundledLineOrPersistAfterClosing() {
        let app = launch()
        activate(app.tabBars.buttons["Library"].firstMatch)
        activate(app.buttons["library.lessons"].firstMatch)
        activate(element("library.kind", in: app))
        let reading = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ OR label == %@", "Read & understand", "Đọc và hiểu")).firstMatch
        // Use the same menu query and direct tap as LearningLibraryTests.open.
        XCTAssertTrue(reading.waitForExistence(timeout: 8))
        reading.tap()
        let bundled = app.buttons["library.deck.passage:passage-0"].firstMatch
        activate(bundled)
        let line = app.staticTexts["library.prompt"].firstMatch
        XCTAssertTrue(line.waitForExistence(timeout: 8))
        let first = line.label
        activate(app.buttons["library.next"].firstMatch)
        FixtureUI.wait(line, until: NSPredicate(format: "exists == true AND label != %@", first))
        let resumed = line.label
        activate(app.navigationBars.firstMatch.buttons.firstMatch)

        let open = app.buttons["library.draft.new"].firstMatch
        let close = app.buttons["library.draft.close"].firstMatch
        activate(open)
        let draft = element("library.draft.passage", in: app)
        let start = app.buttons["library.draft.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        XCTAssertFalse(start.isEnabled)
        activate(draft)
        draft.typeText("Private fixture. Next sentence.")
        activate(start)
        let privatePrompt = app.staticTexts["Private fixture. Next sentence."].firstMatch
        XCTAssertTrue(privatePrompt.waitForExistence(timeout: 8))
        activate(close)
        FixtureUI.wait(close, until: NSPredicate(format: "exists == false"))
        activate(open)
        XCTAssertTrue(start.waitForExistence(timeout: 8))
        XCTAssertFalse(start.isEnabled)
        activate(close)
        FixtureUI.wait(close, until: NSPredicate(format: "exists == false"))
        activate(bundled)
        FixtureUI.wait(line, until: NSPredicate(format: "exists == true AND label == %@", resumed))
    }
}
#endif
