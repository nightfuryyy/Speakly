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

    /// The page's buttons are enabled again while the synthetic picker is still sliding away, and a
    /// tap during that animation opens nothing. Leave only once the picker has really gone.
    private func pick(_ option: String, in app: XCUIApplication,
                      file: StaticString = #filePath, line: UInt = #line) {
        tap(option, in: app, file: file, line: line)
        FixtureUI.wait(element(option, in: app), until: NSPredicate(format: "exists == false"),
                       timeout: 20, file: file, line: line)
    }

    /// Use for a control placed in view by the learner's navigation or a real scroll anchor.
    /// Deliberately do not run a long exploratory swipe loop on the cold path.
    private func tapReady(_ control: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.wait(control, until: NSPredicate(format: "exists == true AND enabled == true"), file: file, line: line)
        XCTAssertTrue(control.isHittable, "Expected the visible learner control", file: file, line: line)
        control.tap()
    }

    private func expectFilename(_ identifier: String, prefix: String, suffix: String, in app: XCUIApplication,
                                file: StaticString = #filePath, line: UInt = #line) {
        let row = app.staticTexts[identifier].firstMatch
        FixtureUI.wait(row, until: NSPredicate(format: "exists == true AND label BEGINSWITH %@ AND label ENDSWITH %@",
                                               prefix, suffix), file: file, line: line)
    }

    func testW31LocalImportValidThenBadReplacementKeepsLessonAndCanClose() {
        let app = openLibrary()
        tap("library.localTrack", in: app)
        let source = "media.local"
        let picker = source + ".fixture.choose."
        tap(source + ".media", in: app)
        pick(picker + "wave", in: app)
        expectFilename(source + ".mediaName", prefix: "Audio: ", suffix: ".wav", in: app)
        tap(source + ".subtitles", in: app)
        pick(picker + "cancel", in: app)
        let open = app.buttons[source + ".open"].firstMatch
        FixtureUI.wait(open, until: NSPredicate(format: "exists == true AND enabled == false"))
        XCTAssertFalse(element(source + ".subtitlesName", in: app).exists, "Canceled selection must not stage captions")
        expectFilename(source + ".mediaName", prefix: "Audio: ", suffix: ".wav", in: app)

        tap(source + ".subtitles", in: app)
        pick(picker + "local-vtt", in: app)
        expectFilename(source + ".subtitlesName", prefix: "Subtitles: ", suffix: ".vtt", in: app)
        tapReady(open)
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
        pick(picker + "wave", in: app)
        expectFilename(source + ".mediaName", prefix: "Audio: ", suffix: ".wav", in: app)
        print("SPEAKLY_PARITY:media-audio-ready")
        // The staged-file bar has just appeared over the bottom of the open lesson.
        let subtitles = element(source + ".subtitles", in: app)
        let staged = app.staticTexts[source + ".mediaName"].firstMatch
        FixtureUI.uncover(subtitles, above: staged, in: app)
        subtitles.tap()
        XCTAssertTrue(element(picker + "oversized", in: app).waitForExistence(timeout: 10),
                      "Picker did not open: row \(subtitles.frame), bar \(staged.frame), "
                      + "enabled \(subtitles.isEnabled), sheets \(app.sheets.count)")
        pick(picker + "oversized", in: app)
        expectFilename(source + ".subtitlesName", prefix: "Subtitles: ", suffix: ".vtt", in: app)
        print("SPEAKLY_PARITY:media-subtitles-ready")
        // This must be a replacement, not a fresh import after losing the old view state.
        FixtureUI.wait(open, until: NSPredicate(format: "exists == true AND enabled == true AND label == %@",
                                                "Replace current lesson"))
        tapReady(open)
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

        // The rejected files are still staged, so their bar still covers the end of the lesson.
        let close = element(source + ".close", in: app)
        FixtureUI.uncover(close, above: staged, in: app)
        close.tap()
        FixtureUI.wait(transcript, until: NSPredicate(format: "exists == false"))
        XCTAssertFalse(element(source + ".play", in: app).exists)
        print("SPEAKLY_PARITY:media-closed")
    }

    func testSavedLocalLineCanBeFoundInLibraryAfterRelaunch() {
        let app = openLibrary()
        tap("library.localTrack", in: app)
        tap("media.local.media", in: app)
        pick("media.local.fixture.choose.wave", in: app)
        tap("media.local.subtitles", in: app)
        pick("media.local.fixture.choose.local-vtt", in: app)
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
        pick("youtube.captions.fixture.choose.short-vtt", in: app)
        tap("youtube.captions.save", in: app, towardEnd: true)
        let saved = app.staticTexts["Saved on this device."].firstMatch
        FixtureUI.wait(saved, until: NSPredicate(format: "exists == true"))
        XCTAssertFalse(app.webViews.firstMatch.exists)
        print("SPEAKLY_PARITY:media-both-saved")

        // A fresh application handle prevents an old screen, keyboard or element handle
        // from satisfying any assertion after the process genuinely stops.
        let args = app.launchArguments
        print("SPEAKLY_PARITY:media-restart-begin")
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5), "The original process must stop")
        print("SPEAKLY_PARITY:media-terminated")
        let cold = XCUIApplication()
        cold.launchArguments = args
        cold.launch()
        print("SPEAKLY_PARITY:media-cold-launched")
        tapReady(cold.tabBars.buttons.element(boundBy: 1))
        FixtureUI.wait(element("library.home.title", in: cold), until: NSPredicate(format: "exists == true"))
        print("SPEAKLY_PARITY:media-library-loaded")

        let search = element("library.home.search", in: cold)
        if !search.exists || !search.isHittable { cold.swipeUp() }
        tapReady(search)
        search.typeText("nearby in time")
        FixtureUI.wait(search, until: NSPredicate(format: "exists == true AND value == %@", "nearby in time"))
        tapReady(cold.buttons["library.home.submitSearch"].firstMatch)
        FixtureUI.wait(cold.keyboards.firstMatch, until: NSPredicate(format: "exists == false"))
        print("SPEAKLY_PARITY:media-search-submitted")

        func hit(_ video: String) -> XCUIElement {
            cold.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
                                              "library.match.saved.", video)).firstMatch
        }
        let first = hit("QATest01234")
        let second = hit("QATest05678")
        for match in [first, second] {
            FixtureUI.wait(match, until: NSPredicate(format: "exists == true AND enabled == true"))
            XCTAssertTrue(match.isHittable)
        }
        XCTAssertNotEqual(first.identifier, second.identifier, "Each video must have its own actionable search result")
        print("SPEAKLY_PARITY:media-hits")

        let targets = [("QATest01234", "02:11–02:14"), ("QATest05678", "03:41–03:44")]
        for (index, target) in targets.enumerated() {
            tapReady(hit(target.0))
            let current = element("youtube.captions.selected", in: cold)
            FixtureUI.wait(current, until: NSPredicate(format: "exists == true AND label CONTAINS %@", target.1))
            XCTAssertFalse(current.frame.intersection(cold.frame).isEmpty, "The saved passage should open in view")
            let source = cold.staticTexts["youtube.captions.savedVideo"].firstMatch
            FixtureUI.wait(source, until: NSPredicate(format: "exists == true AND label == %@", "Saved video: " + target.0))
            XCTAssertFalse(source.frame.intersection(cold.frame).isEmpty, "The restored video identity should be visible")
            tapReady(cold.buttons["youtube.captions.transcript"].firstMatch)
            let words = cold.staticTexts["youtube.captions.transcript.line.1"].firstMatch
            FixtureUI.wait(words, until: NSPredicate(format: "exists == true AND label == %@",
                                                     "This line is nearby in time but not contiguous."))
            XCTAssertFalse(words.frame.intersection(cold.frame).isEmpty, "The exact shared transcript should be visible")
            XCTAssertFalse(cold.webViews.firstMatch.exists)
            if index == 0 {
                print("SPEAKLY_PARITY:media-restored-a")
                tapReady(cold.navigationBars.buttons.element(boundBy: 0))
                // Read the exact retained query from the results header, without scrolling away.
                let summary = element("library.home.searchResults", in: cold)
                FixtureUI.wait(summary, until: NSPredicate(format: "exists == true AND value == %@",
                                                           "Search query: nearby in time"))
                FixtureUI.wait(hit(targets[1].0), until: NSPredicate(format: "exists == true AND enabled == true"))
            } else {
                print("SPEAKLY_PARITY:media-restored-b")
            }
        }
    }

    private func checkSavedCaption(_ answer: String, score: String, in app: XCUIApplication) {
        let check = app.buttons["youtube.captions.dictation.check"].firstMatch
        FixtureUI.wait(check, until: NSPredicate(format: "exists == true AND enabled == false"))
        let input = element("youtube.captions.dictation.answer", in: app)
        tapReady(input)
        let keyboard = app.keyboards.firstMatch
        FixtureUI.wait(keyboard, until: NSPredicate(format: "exists == true"))
        print("SPEAKLY_PARITY:media-due-input")
        input.typeText(answer)
        FixtureUI.wait(input, until: NSPredicate(format: "exists == true AND value == %@", answer))
        print("SPEAKLY_PARITY:media-due-draft")

        // The practice's own Check remains actionable while the keyboard is open,
        // even when the retry is pushed inside the Today/Review navigation sheet.
        FixtureUI.wait(check, until: NSPredicate(format: "exists == true AND enabled == true AND hittable == true"))
        check.tap()
        print("SPEAKLY_PARITY:media-due-submitted")
        FixtureUI.wait(keyboard, until: NSPredicate(format: "exists == false"))
        let result = app.staticTexts["youtube.captions.dictation.score"].firstMatch
        FixtureUI.wait(result, until: NSPredicate(format: "exists == true AND label == %@", "Text match: " + score))
        XCTAssertFalse(result.frame.intersection(app.frame).isEmpty, "The grade must stay visible in the same exercise")
        print("SPEAKLY_PARITY:media-due-scored")
        // The receipt follows the real actor write, not merely the on-screen score.
        let committed = app.staticTexts["youtube.captions.dictation.committed"].firstMatch
        FixtureUI.wait(committed, until: NSPredicate(format: "exists == true AND label == %@", "Review updated on this device."))
        XCTAssertFalse(committed.frame.intersection(app.frame).isEmpty, "The saved correction must stay visible")
        print("SPEAKLY_PARITY:media-due-persisted")
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }

    private func assertSavedCaptionCue(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let selected = app.staticTexts["youtube.captions.selected"].firstMatch
        FixtureUI.wait(selected, until: NSPredicate(format: "exists == true AND label == %@", "Selected passage · 02:11–02:14"),
                       file: file, line: line)
        let video = app.staticTexts["youtube.captions.savedVideo"].firstMatch
        FixtureUI.wait(video, until: NSPredicate(format: "exists == true AND label == %@", "Saved video: QATest01234"),
                       file: file, line: line)
        XCTAssertFalse(app.webViews.firstMatch.exists, file: file, line: line)
    }

    func testSavedVideoMistakeReopensInReviewAndClearsWithoutLoadingYouTube() {
        let reference = "This line is nearby in time but not contiguous."
        // Arrange an existing saved source only. A learner still supplies both actual grades.
        let app = openLibrary(extra: ["-mediaDueSourceFixture"])
        tap("library.youtube", in: app)
        let shelf = app.buttons["media.shelf"].firstMatch
        FixtureUI.wait(shelf, until: NSPredicate(format: "exists == true AND enabled == true AND value == %@",
                                                  "1 source, collapsed"))
        tapReady(shelf)
        let passage = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@",
            "media.shelf.line.", "2 · " + reference)).firstMatch
        tapReady(passage)
        assertSavedCaptionCue(in: app)
        print("SPEAKLY_PARITY:media-due-source")
        tapReady(app.buttons["youtube.captions.dictate"].firstMatch)
        checkSavedCaption("different", score: "0%", in: app)
        print("SPEAKLY_PARITY:media-due-wrong")

        let args = app.launchArguments
        print("SPEAKLY_PARITY:media-restart-begin")
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 5), "The original process must stop")
        print("SPEAKLY_PARITY:media-terminated")
        let cold = XCUIApplication()
        cold.launchArguments = args
        cold.launch()
        print("SPEAKLY_PARITY:media-due-cold")

        let reviewTab = cold.tabBars.buttons.element(boundBy: 2)
        let todayTab = cold.tabBars.buttons.element(boundBy: 0)
        tapReady(reviewTab)
        let due = cold.buttons["review.openDictation"].firstMatch
        FixtureUI.wait(due, until: NSPredicate(format: "exists == true AND label == %@", "Review dictation mistakes · 1"))
        tapReady(todayTab)
        let today = cold.buttons["today.resumeDue"].firstMatch
        FixtureUI.wait(today, until: NSPredicate(format: "exists == true AND label == %@", "Review dictation mistakes · 1"))
        print("SPEAKLY_PARITY:media-due-counted")

        // A single waiting item opens directly, without a menu.
        tapReady(today)
        let heading = cold.staticTexts["media.dictation.retry"].firstMatch
        FixtureUI.wait(heading, until: NSPredicate(format: "exists == true AND label == %@", "Review mistakes: 1"))
        let retry = cold.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label CONTAINS %@",
            "media.dictation.retry.saved.", "QATest01234 · Line 2")).firstMatch
        tapReady(retry)
        assertSavedCaptionCue(in: cold)
        print("SPEAKLY_PARITY:media-due-cue")
        checkSavedCaption(reference, score: "100%", in: cold)
        let reveal = cold.buttons["youtube.captions.transcript"].firstMatch
        tapReady(reveal)
        let original = cold.staticTexts["youtube.captions.transcript.line.1"].firstMatch
        FixtureUI.wait(original, until: NSPredicate(format: "exists == true AND label == %@", reference))
        XCTAssertFalse(original.frame.intersection(cold.frame).isEmpty, "The exact saved caption must be visible")
        XCTAssertFalse(cold.webViews.firstMatch.exists)
        print("SPEAKLY_PARITY:media-due-correct")

        tapReady(cold.navigationBars.buttons.element(boundBy: 0))
        let empty = cold.staticTexts["media.dictation.emptyDue"].firstMatch
        FixtureUI.wait(empty, until: NSPredicate(format: "exists == true AND label == %@", "No dictation mistakes are due."))
        tapReady(cold.buttons["practice.shortcut.close"].firstMatch)
        FixtureUI.wait(today, until: NSPredicate(format: "exists == false"))
        tapReady(reviewTab)
        FixtureUI.wait(due, until: NSPredicate(format: "exists == false"))
        print("SPEAKLY_PARITY:media-due-cleared")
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
        pick(picker + "late-vtt", in: app)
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
        pick(picker + "short-vtt", in: app)
        let fallback = element(captions + ".noScenes", in: app)
        FixtureUI.read(fallback, in: app)
        FixtureUI.wait(selected, until: NSPredicate(format: "label CONTAINS %@", "02:03–02:05"))
        FixtureUI.tap(element(captions + ".choice.1", in: app), in: app)
        FixtureUI.wait(selected, until: NSPredicate(format: "label CONTAINS %@", "02:11–02:14"))
        XCTAssertFalse(element(captions + ".seek", in: app).exists)
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }
}
