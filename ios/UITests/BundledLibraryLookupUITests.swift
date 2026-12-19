#if targetEnvironment(simulator)
import Foundation
import XCTest

@MainActor
final class BundledLibraryLookupUITests: XCTestCase {
    func testLibraryFindsBundledSentenceWhenPersonalReviewCannotOpen() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-fixtureRun", UUID().uuidString, "-speakly.locale", "en",
                               "-reviewFilesFixture", "-reviewFixtureUnreadableSnapshot"]
        app.launch()

        let unavailable = app.buttons["Progress unavailable. Reload"].firstMatch
        XCTAssertTrue(unavailable.waitForExistence(timeout: 8), "The production Review open must fail.")
        let today = app.staticTexts["lesson.prompt"].firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 8))
        let startingSentence = today.label

        FixtureUI.tap(app.tabBars.buttons["Library"], in: app)
        let search = app.descendants(matching: .any).matching(identifier: "library.home.search").firstMatch
        FixtureUI.tap(search, in: app)
        search.typeText("quan co nhung co nao")
        let match = app.descendants(matching: .any).matching(identifier: "library.match.sentence.0-1").firstMatch
        FixtureUI.tap(match, in: app)
        let lesson = app.descendants(matching: .any).matching(identifier: "library.prompt").firstMatch
        FixtureUI.wait(lesson, until: NSPredicate(format: "exists == true AND label == %@", "What sizes do you have?"))

        FixtureUI.tap(app.tabBars.buttons["Today"], in: app)
        FixtureUI.wait(today, until: NSPredicate(format: "exists == true AND label == %@", startingSentence))
        XCTAssertTrue(unavailable.exists, "Searching the bundle did not repair or rewrite the personal snapshot.")
        XCTAssertFalse(app.alerts.firstMatch.exists)
    }
}
#endif
