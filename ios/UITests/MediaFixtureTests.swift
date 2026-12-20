import Foundation
import XCTest

/// Both cases use real view state and parsers, with app-owned bytes in the simulator's tmp directory.
@MainActor
final class MediaFixtureTests: XCTestCase {
    private func openLibrary(extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString,
                               "-mediaFilesFixture", "-speakly.locale", "en"] + extra
        app.launch()
        let library = app.tabBars.buttons.element(boundBy: 1)
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        library.tap()
        return app
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func tap(_ identifier: String, in app: XCUIApplication, towardEnd: Bool? = nil,
                     file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.tap(element(identifier, in: app), in: app, towardEnd: towardEnd, file: file, line: line)
    }

    func testW31LocalImportValidThenBadReplacementKeepsLessonAndCanClose() {
        let app = openLibrary()
        tap("library.localTrack", in: app)
        let source = "media.local"
        let picker = source + ".fixture.choose."
        tap(source + ".media", in: app)
        tap(picker + "wave", in: app)
        tap(source + ".subtitles", in: app)
        tap(picker + "cancel", in: app)
        let open = element(source + ".open", in: app)
        FixtureUI.reach(open, in: app)
        XCTAssertFalse(open.isEnabled, "Canceled selection must not import a lesson")

        tap(source + ".subtitles", in: app)
        tap(picker + "local-vtt", in: app)
        tap(source + ".open", in: app)
        tap(source + ".reveal", in: app)
        let transcript = element(source + ".transcript", in: app)
        FixtureUI.read(transcript, in: app)
        XCTAssertEqual(transcript.label, "The blue parcel arrived this morning.")

        let previous = element(source + ".previousCue", in: app)
        FixtureUI.reach(previous, in: app)
        XCTAssertFalse(previous.isEnabled)
        let next = element(source + ".nextCue", in: app)
        FixtureUI.tap(next, in: app)
        FixtureUI.wait(next, until: NSPredicate(format: "exists == true AND enabled == false"))
        tap(source + ".reveal", in: app)
        FixtureUI.read(transcript, in: app)
        XCTAssertEqual(transcript.label, "Please leave it beside the green notebook.")
        print("SPEAKLY_PARITY:media-selected")

        tap(source + ".media", in: app, towardEnd: true)
        tap(picker + "wave", in: app)
        tap(source + ".subtitles", in: app, towardEnd: true)
        tap(picker + "oversized", in: app)
        // This must be a replacement, not a fresh import after losing the old view state.
        FixtureUI.wait(open, until: NSPredicate(format: "exists == true AND enabled == true AND label == %@",
                                                "Replace current lesson"))
        FixtureUI.tap(open, in: app)
        let error = app.staticTexts[source + ".problem"].firstMatch
        FixtureUI.wait(error, until: NSPredicate(format: "exists == true AND label == %@",
                                                "The file is too large or has too many cues."))
        let resume = app.buttons[source + ".returnToCue"].firstMatch
        FixtureUI.wait(resume, until: NSPredicate(format: "exists == true AND enabled == true AND label == %@", "Return to line 2"))
        resume.tap()
        FixtureUI.wait(transcript, until: NSPredicate(format: "exists == true AND label == %@",
                                                      "Please leave it beside the green notebook."))
        FixtureUI.read(transcript, in: app, towardEnd: false)
        XCTAssertEqual(transcript.label, "Please leave it beside the green notebook.")
        print("SPEAKLY_PARITY:media-rejected")

        tap(source + ".close", in: app, towardEnd: true)
        FixtureUI.wait(transcript, until: NSPredicate(format: "exists == false"))
        XCTAssertFalse(element(source + ".play", in: app).exists)
        print("SPEAKLY_PARITY:media-closed")
    }

    func testSavedLocalLineCanBeFoundInLibraryAfterRelaunch() {
        let app = openLibrary()
        tap("library.localTrack", in: app)
        tap("media.local.media", in: app)
        tap("media.local.fixture.choose.wave", in: app)
        tap("media.local.subtitles", in: app)
        tap("media.local.fixture.choose.local-vtt", in: app)
        tap("media.local.open", in: app)
        let slider = app.sliders["media.local.cueSlider"].firstMatch
        FixtureUI.reach(slider, in: app)
        slider.adjust(toNormalizedSliderPosition: 1)
        tap("media.local.saveSource", in: app)
        FixtureUI.read(app.staticTexts["Saved on this device."].firstMatch, in: app)
        app.terminate(); app.launch()
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 1), in: app)
        let search = element("library.home.search", in: app)
        FixtureUI.tap(search, in: app)
        search.typeText("beside the green notebook")
        let hit = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@",
                                                   "library.match.saved.", ".1")).firstMatch
        FixtureUI.tap(hit, in: app)
        tap("media.local.reveal", in: app)
        let line = element("media.local.transcript", in: app)
        FixtureUI.read(line, in: app)
        XCTAssertEqual(line.label, "Please leave it beside the green notebook.")
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }

    func testLibrarySameCaptionInTwoVideosRestoresOnlyTheChosenSourceWithoutAPlayer() {
        // Set up exactly one duplicate through the real shelf; the other must be imported and saved in the UI.
        let app = openLibrary(extra: ["-mediaCompareSourceFixture"])
        tap("library.youtube", in: app)
        let shelf = app.buttons["media.shelf"].firstMatch
        let seedProblem = app.staticTexts["youtube.captions.fixture.seedFailed"].firstMatch
        let seedOutcome = app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN %@",
            ["media.shelf", "youtube.captions.fixture.seedFailed"])).firstMatch
        XCTAssertTrue(seedOutcome.waitForExistence(timeout: 8), "No durable synthetic caption fixture was shown.")
        XCTAssertFalse(seedProblem.exists, "The synthetic caption fixture could not be saved.")
        FixtureUI.wait(shelf, until: NSPredicate(format: "exists == true AND enabled == true AND value == %@",
                                                  "1 source, collapsed"))
        FixtureUI.tap(shelf, in: app)
        let seeded = app.staticTexts["YouTube · QATest05678"].firstMatch
        FixtureUI.read(seeded, in: app, towardEnd: true)
        XCTAssertEqual(seeded.label, "YouTube · QATest05678")
        FixtureUI.tap(shelf, in: app, towardEnd: false)
        let address = element("youtube.address", in: app)
        FixtureUI.tap(address, in: app)
        address.typeText("QATest01234")
        tap("youtube.captions.open", in: app)
        tap("youtube.captions.choose", in: app)
        tap("youtube.captions.fixture.choose.short-vtt", in: app)
        tap("youtube.captions.save", in: app, towardEnd: true)
        let saved = app.staticTexts["Saved on this device."].firstMatch
        FixtureUI.wait(saved, until: NSPredicate(format: "exists == true"))
        XCTAssertFalse(app.webViews.firstMatch.exists)
        print("SPEAKLY_PARITY:media-saved")

        app.terminate()
        app.launch()
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 1), in: app)
        let search = element("library.home.search", in: app)
        FixtureUI.tap(search, in: app)
        search.typeText("nearby in time\n")
        FixtureUI.wait(app.keyboards.firstMatch, until: NSPredicate(format: "exists == false"))

        let targets = [("QATest01234", "02:11–02:14"), ("QATest05678", "03:41–03:44")]
        for (index, target) in targets.enumerated() {
            let hit = app.buttons.matching(NSPredicate(
                format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "library.match.saved.", target.0)).firstMatch
            FixtureUI.tap(hit, in: app, towardEnd: true)
            let current = element("youtube.captions.selected", in: app)
            FixtureUI.wait(current, until: NSPredicate(format: "exists == true AND label CONTAINS %@", target.1))
            FixtureUI.read(current, in: app)
            let source = element("youtube.captions.savedVideo", in: app)
            FixtureUI.read(source, in: app, towardEnd: true)
            XCTAssertEqual(source.label, "Saved video: " + target.0)
            tap("youtube.captions.transcript", in: app, towardEnd: true)
            let words = app.staticTexts["This line is nearby in time but not contiguous."].firstMatch
            FixtureUI.read(words, in: app, towardEnd: true)
            XCTAssertEqual(words.label, "This line is nearby in time but not contiguous.")
            XCTAssertFalse(app.webViews.firstMatch.exists)
            print("SPEAKLY_PARITY:media-restored")
            if index + 1 < targets.count {
                FixtureUI.tap(app.navigationBars.buttons.element(boundBy: 0), in: app)
                XCTAssertEqual(search.value as? String, "nearby in time")
            }
        }
    }

    func testSavedVideoMistakeReopensInReviewAndClearsWithoutLoadingYouTube() {
        let app = openLibrary()
        tap("library.youtube", in: app)
        let url = element("youtube.address", in: app)
        FixtureUI.tap(url, in: app); url.typeText("QATest01234")
        tap("youtube.captions.open", in: app); tap("youtube.captions.choose", in: app)
        tap("youtube.captions.fixture.choose.short-vtt", in: app)
        tap("youtube.captions.choice.1", in: app); tap("youtube.captions.save", in: app)
        FixtureUI.read(app.staticTexts["Saved on this device."].firstMatch, in: app)
        tap("youtube.captions.dictate", in: app)
        let answer = element("youtube.captions.dictation.answer", in: app)
        FixtureUI.tap(answer, in: app); answer.typeText("different")
        FixtureUI.reach(app.buttons["youtube.captions.keyboardDone"].firstMatch, in: app)
        tap("youtube.captions.keyboardCheck", in: app)
        FixtureUI.wait(app.keyboards.firstMatch, until: NSPredicate(format: "exists == false"))
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 2), in: app)
        let due = element("review.openDictation", in: app)
        FixtureUI.reach(due, in: app)
        XCTAssertEqual(due.label, "Review dictation mistakes · 1")
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 0), in: app)
        let today = element("today.resumeDue", in: app)
        FixtureUI.reach(today, in: app)
        XCTAssertEqual(today.label, "Continue and review · 1")
        FixtureUI.tap(today, in: app)
        FixtureUI.tap(app.buttons["Review dictation mistakes · 1"].firstMatch, in: app)
        let heading = app.staticTexts["media.dictation.retry"].firstMatch
        FixtureUI.read(heading, in: app)
        XCTAssertEqual(heading.label, "Review mistakes: 1")
        let retry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "media.dictation.retry.saved.", "QATest01234 · Line 2")).firstMatch
        FixtureUI.tap(retry, in: app)
        let selected = element("youtube.captions.selected", in: app)
        FixtureUI.read(selected, in: app)
        XCTAssertTrue(selected.label.contains("02:11–02:14"), selected.label)
        FixtureUI.tap(answer, in: app); answer.typeText("This line is nearby in time but not contiguous.")
        tap("youtube.captions.keyboardCheck", in: app)
        FixtureUI.wait(app.keyboards.firstMatch, until: NSPredicate(format: "exists == false"))
        let score = app.staticTexts["youtube.captions.dictation.score"].firstMatch
        FixtureUI.read(score, in: app)
        XCTAssertEqual(score.label, "Text match: 100%")
        XCTAssertFalse(app.webViews.firstMatch.exists)
        FixtureUI.tap(app.navigationBars.buttons.element(boundBy: 0), in: app)
        let empty = app.staticTexts["media.dictation.emptyDue"].firstMatch
        FixtureUI.read(empty, in: app)
        XCTAssertEqual(empty.label, "No dictation mistakes are due.")
        FixtureUI.tap(app.navigationBars.buttons["Done"].firstMatch, in: app)
        FixtureUI.wait(today, until: NSPredicate(format: "exists == false"))
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 2), in: app)
        FixtureUI.wait(due, until: NSPredicate(format: "exists == false"))
    }

    func testC24CaptionsRenderContiguousScenesBeyondTwoMinutesAndGatedSeek() {
        let app = openLibrary()
        tap("library.youtube", in: app)
        let address = element("youtube.address", in: app)
        FixtureUI.tap(address, in: app)
        address.typeText("QATest01234")
        let captions = "youtube.captions"
        let picker = captions + ".fixture.choose."
        tap(captions + ".open", in: app)
        XCTAssertFalse(app.webViews.firstMatch.exists)

        tap(captions + ".choose", in: app)
        tap(picker + "late-vtt", in: app)
        let selected = element(captions + ".selected", in: app)
        FixtureUI.read(selected, in: app)
        XCTAssertTrue(selected.label.contains("00:05–00:17"))

        tap(captions + ".choice.1", in: app)
        FixtureUI.wait(selected, until: NSPredicate(format: "label CONTAINS %@", "02:03–02:18"))
        XCTAssertFalse(element(captions + ".choice.2", in: app).exists,
                       "Disconnected, short caption should not be another scene")
        XCTAssertFalse(element(captions + ".seek", in: app).exists, "Seek requires an explicit player load")
        XCTAssertFalse(app.webViews.firstMatch.exists)

        tap(captions + ".choose", in: app)
        tap(picker + "short-vtt", in: app)
        let fallback = element(captions + ".noScenes", in: app)
        FixtureUI.read(fallback, in: app)
        FixtureUI.wait(selected, until: NSPredicate(format: "label CONTAINS %@", "02:03–02:05"))
        FixtureUI.tap(element(captions + ".choice.1", in: app), in: app)
        FixtureUI.wait(selected, until: NSPredicate(format: "label CONTAINS %@", "02:11–02:14"))
        XCTAssertFalse(element(captions + ".seek", in: app).exists)
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }
}
