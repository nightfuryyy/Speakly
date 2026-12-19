import Foundation
import XCTest

/// Both cases use real view state and parsers, with app-owned bytes in the simulator's tmp directory.
@MainActor
final class MediaFixtureTests: XCTestCase {
    private func openLibrary() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString,
                               "-mediaFilesFixture", "-speakly.locale", "en"]
        app.launch()
        let library = app.tabBars.buttons.element(boundBy: 1)
        XCTAssertTrue(library.waitForExistence(timeout: 10))
        library.tap()
        return app
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func tap(_ identifier: String, in app: XCUIApplication,
                     file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.tap(element(identifier, in: app), in: app, file: file, line: line)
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
        FixtureUI.reach(transcript, in: app)
        XCTAssertEqual(transcript.label, "The blue parcel arrived this morning.")

        let slider = app.sliders[source + ".cueSlider"].firstMatch
        FixtureUI.reach(slider, in: app)
        slider.adjust(toNormalizedSliderPosition: 1)
        tap(source + ".reveal", in: app)
        FixtureUI.wait(transcript, until: NSPredicate(format: "label == %@", "Please leave it beside the green notebook."))

        tap(source + ".media", in: app)
        tap(picker + "wave", in: app)
        tap(source + ".subtitles", in: app)
        tap(picker + "oversized", in: app)
        tap(source + ".open", in: app)
        // An error is announced to the user, not a tappable control.
        let error = app.staticTexts[source + ".problem"]
        FixtureUI.wait(error, until: NSPredicate(format: "exists == true AND label CONTAINS %@", "too large"))
        XCTAssertTrue(error.label.contains("too large"), error.label)
        FixtureUI.reach(transcript, in: app)
        XCTAssertEqual(transcript.label, "Please leave it beside the green notebook.")

        tap(source + ".close", in: app)
        FixtureUI.wait(transcript, until: NSPredicate(format: "exists == false"))
        XCTAssertFalse(element(source + ".play", in: app).exists)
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
        let app = openLibrary()
        for video in ["QATest01234", "QATest05678"] {
            tap("library.youtube", in: app)
            let address = element("youtube.address", in: app)
            FixtureUI.tap(address, in: app); address.typeText(video)
            tap("youtube.captions.open", in: app)
            tap("youtube.captions.choose", in: app)
            tap("youtube.captions.fixture.choose.short-vtt", in: app)
            tap("youtube.captions.save", in: app)
            FixtureUI.read(app.staticTexts["Saved on this device."].firstMatch, in: app)
            FixtureUI.tap(app.navigationBars.buttons.element(boundBy: 0), in: app)
        }
        app.terminate(); app.launch()
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 1), in: app)
        let search = element("library.home.search", in: app)
        FixtureUI.tap(search, in: app)
        search.typeText("nearby in time")
        for id in ["QATest01234", "QATest05678"] {
            let hit = app.buttons.matching(NSPredicate(
                format: "identifier BEGINSWITH %@ AND label CONTAINS %@", "library.match.saved.", id)).firstMatch
            FixtureUI.tap(hit, in: app)
            XCTAssertEqual(element("youtube.address", in: app).value as? String, id)
            let current = element("youtube.captions.selected", in: app)
            FixtureUI.wait(current, until: NSPredicate(format: "exists AND label CONTAINS %@", "02:11–02:14"))
            XCTAssertFalse(app.webViews.firstMatch.exists)
            FixtureUI.tap(app.navigationBars.buttons.element(boundBy: 0), in: app)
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
        let retry = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "media.dictation.retry.saved.")).firstMatch
        FixtureUI.tap(retry, in: app)
        let selected = element("youtube.captions.selected", in: app)
        FixtureUI.wait(selected, until: NSPredicate(format: "exists AND label CONTAINS %@", "02:11–02:14"))
        FixtureUI.tap(answer, in: app); answer.typeText("This line is nearby in time but not contiguous.")
        tap("youtube.captions.keyboardCheck", in: app)
        FixtureUI.wait(app.keyboards.firstMatch, until: NSPredicate(format: "exists == false"))
        FixtureUI.read(app.staticTexts["Text match: 100%"].firstMatch, in: app)
        XCTAssertFalse(app.webViews.firstMatch.exists)
        FixtureUI.tap(app.navigationBars.buttons.element(boundBy: 0), in: app)
        FixtureUI.read(app.staticTexts["No dictation mistakes are due."].firstMatch, in: app)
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
        FixtureUI.reach(selected, in: app)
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
        FixtureUI.reach(fallback, in: app)
        FixtureUI.wait(selected, until: NSPredicate(format: "label CONTAINS %@", "02:03–02:05"))
        FixtureUI.tap(element(captions + ".choice.1", in: app), in: app)
        FixtureUI.wait(selected, until: NSPredicate(format: "label CONTAINS %@", "02:11–02:14"))
        XCTAssertFalse(element(captions + ".seek", in: app).exists)
        XCTAssertFalse(app.webViews.firstMatch.exists)
    }
}
