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
        let front = app.staticTexts["review.front"].firstMatch
        FixtureUI.reach(front, in: app)
        let first = front.label
        tap("review.reveal", in: app)
        tap("review.grade.good", in: app)
        FixtureUI.wait(front, until: NSPredicate(format: "exists == true AND label != %@", first))

        tap("settings.open", in: app)
        FixtureUI.reach(element("review.reminder.scheduled", in: app), in: app)
        XCTAssertFalse(element("review.reminder.waiting", in: app).exists)
        XCTAssertFalse(app.alerts.firstMatch.exists)
        toggle("review.reminder.enabled", to: "0", in: app)
        FixtureUI.wait(element("review.reminder.scheduled", in: app),
                       until: NSPredicate(format: "exists == false"))
        XCTAssertEqual(app.switches["review.reminder.dueOnly"].firstMatch.value as? String, "1")
    }

    func testFilmChangesCueWithoutMixingItsTranscriptOrTranslation() {
        let app = launch()
        tab(1, in: app)
        tap("library.media", in: app)
        tap("media.films", in: app)
        FixtureUI.tap(app.staticTexts["His Girl Friday"].firstMatch, in: app)
        let first = app.staticTexts["Well, would you mind if I sat down?"].firstMatch
        FixtureUI.reach(first, in: app)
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

    func testSongClozeExplainsMistakesAndResetKeepsTheSameSong() {
        let app = launch()
        tab(1, in: app)
        tap("library.media", in: app)
        tap("media.songs", in: app)
        FixtureUI.tap(app.staticTexts["Two Cups of Tea"].firstMatch, in: app)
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
        FixtureUI.reach(blank, in: app)
        XCTAssertFalse(app.staticTexts["Correct."].exists)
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
        tab(1, in: app)
        tap("library.lessons", in: app)
        tap("library.kind", in: app)
        FixtureUI.tap(app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Read & understand")).firstMatch, in: app)
        tap("library.deck.passage:passage-0", in: app)
        let line = element("library.prompt", in: app)
        FixtureUI.reach(line, in: app)
        let first = line.label
        tap("library.next", in: app)
        FixtureUI.wait(line, until: NSPredicate(format: "exists == true AND label != %@", first))
        let resumed = line.label
        FixtureUI.tap(app.navigationBars.buttons.element(boundBy: 0), in: app)

        tap("library.draft.new", in: app)
        let draft = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Paste a passage in English")).firstMatch
        let start = app.buttons["library.draft.start"].firstMatch
        FixtureUI.reach(start, in: app)
        XCTAssertFalse(start.isEnabled)
        FixtureUI.tap(draft, in: app)
        draft.typeText("Private fixture. Next sentence.")
        FixtureUI.tap(start, in: app)
        let privatePrompt = app.staticTexts["Private fixture. Next sentence."].firstMatch
        FixtureUI.reach(privatePrompt, in: app)
        tap("library.draft.close", in: app)
        tap("library.draft.new", in: app)
        FixtureUI.reach(start, in: app)
        XCTAssertFalse(start.isEnabled)
        tap("library.draft.close", in: app)
        tap("library.deck.passage:passage-0", in: app)
        FixtureUI.wait(line, until: NSPredicate(format: "exists == true AND label == %@", resumed))
    }
}
#endif
