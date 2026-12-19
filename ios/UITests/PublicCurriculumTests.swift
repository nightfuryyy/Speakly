import XCTest

@MainActor
final class PublicCurriculumTests: XCTestCase {
    func testPublicCatalogStartsOnBundledLessonsUntilUserFetches() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString]
        app.launch()
        let library = app.tabBars.buttons.element(boundBy: 1)
        XCTAssertTrue(library.waitForExistence(timeout: 8))
        library.tap()
        let link = app.descendants(matching: .any).matching(identifier: "library.public").firstMatch
        FixtureUI.tap(link, in: app)
        XCTAssertTrue(app.buttons["public.fetch"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "public.bundled").firstMatch.exists)
        XCTAssertFalse(app.buttons["public.cancel"].exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "public.received").firstMatch.exists)
        // Intentionally do not access the real service in a Simulator test.
    }

    func testRefreshFailureKeepsLastGoodLessonsOpenable() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-curriculumLessonFixture", "-fixtureRun", UUID().uuidString]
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
        tap("library.public")
        XCTAssertFalse(element("public.received").exists)
        tap("public.fetch")
        XCTAssertTrue(element("public.received").waitForExistence(timeout: 6))

        // Network denial on a refresh must not erase page two.
        tap("public.fetch")
        XCTAssertTrue(element("public.failed").waitForExistence(timeout: 6))
        XCTAssertTrue(element("public.received").exists)
        let search = element("public.search")
        FixtureUI.tap(search, in: app)
        search.typeText("Synthetic study Beta")
        let beta = "public.lesson.topic:qa-remote-beta"
        FixtureUI.reach(element(beta), in: app)
        XCTAssertFalse(element("public.lesson.topic:qa-remote-alpha").exists)

        // Update remains reachable while results are filtered. It dismisses
        // the keyboard without clearing the search; opening a cached result
        // invalidates the slow in-flight request.
        let update = app.navigationBars.buttons["public.fetch"].firstMatch
        XCTAssertTrue(update.waitForExistence(timeout: 6))
        FixtureUI.tap(update, in: app)
        XCTAssertTrue(app.navigationBars.buttons["public.cancel"].firstMatch.waitForExistence(timeout: 6))
        FixtureUI.wait(app.keyboards.firstMatch, until: NSPredicate(format: "exists == false"))
        tap(beta)
        let prompt = element("library.prompt")
        XCTAssertTrue(prompt.waitForExistence(timeout: 6))
        XCTAssertEqual(prompt.label, "The blue folder is ready.")
        FixtureUI.tap(app.navigationBars.buttons.firstMatch, in: app)
        XCTAssertTrue(element("public.fetch").waitForExistence(timeout: 6))
        XCTAssertFalse(element("public.cancel").exists)
        FixtureUI.reach(search, in: app, towardEnd: false)
        XCTAssertEqual(search.value as? String, "Synthetic study Beta")
        tap("public.offline")
        XCTAssertTrue(element("public.empty").waitForExistence(timeout: 6))
        XCTAssertFalse(element(beta).exists)
    }
    func testDownloadedPublicTopicAppearsInMainLibraryAndBundleSwitchClearsIt() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-curriculumLessonFixture", "-fixtureRun", UUID().uuidString, "-speakly.locale", "vi"]
        app.launch()
        let library = app.tabBars.buttons.element(boundBy: 1)
        XCTAssertTrue(library.waitForExistence(timeout: 8))
        library.tap()
        func element(_ id: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: id).firstMatch
        }
        FixtureUI.tap(element("library.public"), in: app)
        FixtureUI.tap(element("public.fetch"), in: app)
        XCTAssertTrue(element("public.received").waitForExistence(timeout: 8))
        FixtureUI.tap(app.navigationBars.buttons.firstMatch, in: app)
        FixtureUI.tap(element("library.lessons"), in: app)
        let beta = element("library.deck.topic:qa-remote-beta")
        FixtureUI.tap(beta, in: app)
        XCTAssertEqual(element("library.prompt").label, "The blue folder is ready.")
        XCTAssertTrue(element("curriculum.actualSource").exists)
        FixtureUI.tap(app.navigationBars.buttons.firstMatch, in: app)
        FixtureUI.tap(app.navigationBars.buttons.firstMatch, in: app)
        FixtureUI.tap(element("library.home.bundled"), in: app, towardEnd: false)
        FixtureUI.tap(element("library.lessons"), in: app)
        XCTAssertFalse(beta.exists)
        XCTAssertTrue(element("library.kind").waitForExistence(timeout: 5))
    }

}
