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
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-studyDocumentFixture", "-fixtureRun", UUID().uuidString]
        app.launch()
        let library = app.tabBars.buttons.element(boundBy: 1)
        XCTAssertTrue(library.waitForExistence(timeout: 8))
        library.tap()
        func element(_ id: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: id).firstMatch
        }
        func tap(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
            FixtureUI.tap(element(id), in: app, file: file, line: line)
        }
        tap("library.documents")
        let original = element("documents.lesson.item-l6qqb8-0")
        FixtureUI.reach(original, in: app)

        // Cancel a read whose transport might still return a result.
        tap("documents.import")
        tap("documents.cancelImport")
        FixtureUI.wait(element("documents.import"), until: NSPredicate(format: "enabled == true"))
        XCTAssertFalse(element("documents.preview.temporary").exists)
        FixtureUI.reach(original, in: app)

        // The second attempt is denied. The app keeps the old pack.
        tap("documents.import")
        XCTAssertTrue(element("documents.error").waitForExistence(timeout: 6))
        XCTAssertFalse(element("documents.preview.temporary").exists)
        FixtureUI.reach(original, in: app)

        // Only the third, valid pack is previewed and explicitly opened.
        tap("documents.import")
        tap("documents.preview.temporary")
        let parser = element("documents.lesson.item-ad76j-1")
        FixtureUI.reach(parser, in: app)
        XCTAssertFalse(original.exists)

        let search = app.searchFields.firstMatch
        if !search.exists || !search.isHittable { app.swipeDown() }
        FixtureUI.tap(search, in: app)
        search.typeText("no-matching-string")
        XCTAssertTrue(element("documents.clearFilters").waitForExistence(timeout: 6))
        tap("documents.clearFilters")
        tap("documents.level")
        let b2 = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "B2")).firstMatch
        FixtureUI.tap(b2, in: app)
        tap("documents.random")
        let position = app.staticTexts["documents.practice.position"]
        XCTAssertTrue(position.waitForExistence(timeout: 6))
        XCTAssertTrue(position.label.hasPrefix("1/1"), "The B2 filter should launch exactly one lesson")
        let prompt = element("documents.prompt")
        XCTAssertTrue(prompt.waitForExistence(timeout: 6))
        XCTAssertEqual(prompt.label, "Please test the offline parser.")

        tap("documents.practice.tryAnswer")
        XCTAssertTrue(prompt.waitForExistence(timeout: 6))
        XCTAssertEqual(prompt.label, "What did you test?")
        let answer = element("documents.practice.input")
        FixtureUI.tap(answer, in: app)
        answer.typeText("I tested the parser.")
        let doneTyping = app.buttons["documents.practice.keyboardDone"].firstMatch
        if doneTyping.exists && doneTyping.isHittable { doneTyping.tap() }
        let complete = app.buttons["documents.practice.complete"].firstMatch
        FixtureUI.tap(complete, in: app)
        let summary = app.staticTexts["documents.practice.completed"]
        XCTAssertTrue(summary.waitForExistence(timeout: 8),
                      "Expected the completion heading; save error visible: \(element("documents.practice.saveError").exists)")
        XCTAssertTrue(["Đã xong lượt học", "Practice complete"].contains(summary.label))
        tap("documents.practice.close")
        tap("documents.unfinished")
        XCTAssertTrue(element("documents.clearFilters").waitForExistence(timeout: 6))
        tap("documents.closeTemporary")
        FixtureUI.reach(original, in: app)
        XCTAssertFalse(parser.exists)
    }
}
