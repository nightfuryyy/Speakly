import XCTest

@MainActor
final class StudyDocumentsTests: XCTestCase {
    func testMyDocumentsEntryDoesNotAutomaticallyOpenFiles() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString]
        app.launch()
        let library = app.tabBars.buttons.element(boundBy: 1)
        XCTAssertTrue(library.waitForExistence(timeout: 8))
        library.tap()
        let link = app.descendants(matching: .any).matching(identifier: "library.documents").firstMatch
        FixtureUI.tap(link, in: app)
        XCTAssertTrue(app.buttons["documents.import"].waitForExistence(timeout: 6))
        XCTAssertFalse(app.sheets.firstMatch.exists)
    }

    func testCancelPreviewThenOpenTemporaryPack() {
        continueAfterFailure = false
        // Three imports, two deliberate failures, a whole written practice,
        // filtering and restoration. Use the existing 4-minute cap for this
        // multi-step case, not a larger global or per-control timeout.
        executionTimeAllowance = 240
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-studyDocumentFixture", "-fixtureRun", UUID().uuidString]
        app.launch()
        let library = app.tabBars.buttons.element(boundBy: 1)
        XCTAssertTrue(library.waitForExistence(timeout: 8))
        library.tap()
        func element(_ id: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: id).firstMatch
        }
        func tap(_ id: String, towardEnd: Bool? = nil, file: StaticString = #filePath, line: UInt = #line) {
            FixtureUI.tap(app.buttons[id].firstMatch, in: app, towardEnd: towardEnd, file: file, line: line)
        }
        FixtureUI.tap(element("library.documents"), in: app, towardEnd: true)
        let original = app.buttons["documents.lesson.item-l6qqb8-0"].firstMatch
        FixtureUI.reach(original, in: app, towardEnd: true)

        // Cancel a read whose transport might still return a result.
        tap("documents.import", towardEnd: false)
        tap("documents.cancelImport", towardEnd: true)
        FixtureUI.wait(element("documents.import"), until: NSPredicate(format: "enabled == true"))
        XCTAssertFalse(element("documents.preview.temporary").exists)
        FixtureUI.reach(original, in: app, towardEnd: true)

        print("SPEAKLY_W16:cancelled")

        // The second attempt is denied. The app keeps the old pack.
        tap("documents.import", towardEnd: false)
        XCTAssertTrue(element("documents.error").waitForExistence(timeout: 6))
        XCTAssertFalse(element("documents.preview.temporary").exists)
        FixtureUI.reach(original, in: app, towardEnd: true)

        print("SPEAKLY_W16:denied")

        // Only the third, valid pack is previewed and explicitly opened.
        tap("documents.import", towardEnd: false)
        tap("documents.preview.temporary")
        let parser = app.buttons["documents.lesson.item-ad76j-1"].firstMatch
        FixtureUI.reach(parser, in: app, towardEnd: true)
        XCTAssertFalse(original.exists)

        print("SPEAKLY_W16:temporary")
        let search = app.searchFields.firstMatch
        if !search.exists || !search.isHittable { app.swipeDown() }
        FixtureUI.tap(search, in: app, towardEnd: false)
        search.typeText("zxq\n")
        tap("documents.clearFilters", towardEnd: true)
        FixtureUI.wait(app.keyboards.firstMatch, until: NSPredicate(format: "exists == false"))
        FixtureUI.tap(element("documents.level"), in: app, towardEnd: false)
        let b2 = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "B2")).firstMatch
        // A slow CI menu must be open before FixtureUI scrolls: scrolling the list closes it.
        if !b2.waitForExistence(timeout: 6) { FixtureUI.tap(element("documents.level"), in: app, towardEnd: false) }
        XCTAssertTrue(b2.waitForExistence(timeout: 8), "The level menu did not open")
        FixtureUI.tap(b2, in: app)
        tap("documents.random", towardEnd: true)
        let position = app.staticTexts["documents.practice.position"]
        XCTAssertTrue(position.waitForExistence(timeout: 6))
        XCTAssertTrue(position.label.hasPrefix("1/1"), "The B2 filter should launch exactly one lesson")
        let prompt = element("documents.prompt")
        XCTAssertTrue(prompt.waitForExistence(timeout: 6))
        XCTAssertEqual(prompt.label, "Please test the offline parser.")

        print("SPEAKLY_W16:filtered")
        tap("documents.practice.tryAnswer", towardEnd: true)
        XCTAssertTrue(prompt.waitForExistence(timeout: 6))
        XCTAssertEqual(prompt.label, "What did you test?")
        let answer = element("documents.practice.input")
        FixtureUI.tap(answer, in: app)
        answer.typeText("I tested the parser.")
        let doneTyping = app.buttons["documents.practice.keyboardDone"].firstMatch
        if doneTyping.exists && doneTyping.isHittable { doneTyping.tap() }
        let complete = app.buttons["documents.practice.complete"].firstMatch
        FixtureUI.tap(complete, in: app, towardEnd: true)
        let summary = app.staticTexts["documents.practice.completed"]
        XCTAssertTrue(summary.waitForExistence(timeout: 8),
                      "Expected the completion heading; save error visible: \(element("documents.practice.saveError").exists)")
        XCTAssertTrue(["Đã xong lượt học", "Practice complete"].contains(summary.label))
        #if targetEnvironment(simulator)
        assertStudyPalette()
        #endif
        print("SPEAKLY_W16:completed")
        tap("documents.practice.close")
        // Return through the same visible lesson list. Establish the B2 row
        // before filtering, then walk up to its switch rather than scrolling
        // all the way to the pack summary and back down twice.
        FixtureUI.reach(parser, in: app, towardEnd: true)
        FixtureUI.setSwitch("documents.unfinished", on: true, in: app, towardEnd: false)
        // An off-screen lazy List row is not evidence of an empty result.
        // Scroll to the real empty-state action and prove the completed B2 row is gone.
        let clear = app.buttons["documents.clearFilters"].firstMatch
        FixtureUI.reach(clear, in: app, towardEnd: true)
        XCTAssertTrue(clear.isEnabled)
        XCTAssertFalse(parser.exists)
        print("SPEAKLY_W16:empty")
        let tally = app.staticTexts["documents.packProgress"].firstMatch
        FixtureUI.read(tally, in: app, towardEnd: false)
        XCTAssertTrue(["Hoàn tất 1/2 bài · 0 MP3", "Completed 1/2 lessons · 0 MP3"].contains(tally.label))
        FixtureUI.tap(app.buttons["documents.closeTemporary"].firstMatch, in: app, towardEnd: false)
        FixtureUI.reach(original, in: app, towardEnd: true)
        XCTAssertFalse(parser.exists)
    }

    func testDocumentAdapterTranscribesShadowButDoesNotGradeFreeResponse() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-studyDocumentFixture", "-localSpeechFixture",
                               "-fixtureRun", UUID().uuidString, "-speakly.locale", "en"]
        app.launch()
        FixtureUI.tap(app.tabBars.buttons.element(boundBy: 1), in: app)
        func item(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
        func tap(_ id: String) { FixtureUI.tap(item(id), in: app) }
        tap("library.documents")
        tap("documents.lesson.item-l6qqb8-0")
        tap("library.audio.record")
        tap("library.audio.stop")
        tap("compare.transcribe")
        FixtureUI.wait(item("compare.score"), until: NSPredicate(format: "exists == true AND label CONTAINS 'words'"))
        tap("documents.practice.tryAnswer")
        XCTAssertFalse(item("compare.score").exists)
        XCTAssertFalse(item("library.audio.replay").exists)
        tap("library.audio.record")
        tap("library.audio.stop")
        tap("compare.transcribe")
        FixtureUI.wait(item("compare.draft"), until: NSPredicate(format: "exists == true AND value == %@", "My own answer."))
        XCTAssertFalse(item("compare.score").exists)
        XCTAssertFalse(item("compare.check").exists)
    }

}
