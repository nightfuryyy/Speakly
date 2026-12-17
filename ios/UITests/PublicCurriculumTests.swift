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
        _ = link.waitForExistence(timeout: 2)
        for _ in 0..<4 {
            if link.exists && link.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(link.isHittable)
        link.tap()
        XCTAssertTrue(app.buttons["public.fetch"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "public.bundled").firstMatch.exists)
        XCTAssertFalse(app.buttons["public.cancel"].exists)
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "public.received").firstMatch.exists)
        // Intentionally do not access the real service in a Simulator test.
    }
}
