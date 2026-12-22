#if targetEnvironment(simulator)
import Foundation
import XCTest

/// The client is disabled and has no key. Root-tab chips must still return
/// built-in guidance without filling/sending the question or changing tabs.
@MainActor
final class AssistantContextUITests: XCTestCase {
    func testOfflineGuideQuickTipsMatchActiveTab() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-mockStudio", "-mockStudioNoKey",
                               "-fixtureRun", UUID().uuidString, "-speakly.locale", "vi"]
        app.launch()
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 12))
        checkToday(app)

        let contexts = [
            (1, "Kho bài", "library.find", "Tìm và lọc bài", "ô Tìm trong Kho bài",
             "library.contents", "Kho bài có gì?", "phim, bài hát và nghe chép"),
            (2, "Ôn tập", "review.start", "Ôn câu đã lưu", "thử nhớ câu tiếng Anh",
             "review.schedule", "Khi nào cần ôn lại?", "câu và thẻ đã đến hạn"),
            (3, "Tiến độ", "progress.stats", "Thống kê", "Lượt luyện nói",
             "progress.streak", "Chuỗi ngày tính thế nào?", "theo giờ địa phương"),
            (1, "Kho bài", "advanced.start", "Bài luyện nâng cao", "Nghe chép chỗ dễ sót",
             "advanced.contents", "Bài luyện nâng cao có gì?", "kể lại 4–3–2"),
        ]
        for (index, tabName, firstID, firstLabel, firstReply, secondID, secondLabel, secondReply) in contexts {
            let tab = app.tabBars.buttons.element(boundBy: index)
            FixtureUI.tap(tab, in: app)
            XCTAssertEqual(tab.label, tabName)
            FixtureUI.wait(tab, until: NSPredicate(format: "selected == true"))
            if firstID == "advanced.start" {
                FixtureUI.tap(app.buttons["library.advanced"].firstMatch, in: app)
                XCTAssertTrue(app.staticTexts["advanced.home.title"].firstMatch.waitForExistence(timeout: 8))
            }

            openGuide(app)
            XCTAssertFalse(tip("locate", app).exists)
            XCTAssertFalse(tip("words", app).exists)
            let first = tip(firstID, app)
            XCTAssertEqual(first.label, firstLabel)
            FixtureUI.tap(first, in: app)
            expectLocalReply(firstReply, app)
            let second = tip(secondID, app)
            XCTAssertEqual(second.label, secondLabel)
            FixtureUI.tap(second, in: app)
            expectLocalReply(secondReply, app)

            FixtureUI.tap(app.buttons["assistant.close"].firstMatch, in: app)
            FixtureUI.wait(tab, until: NSPredicate(format: "exists == true AND selected == true"))
        }
    }

    private func checkToday(_ app: XCUIApplication) {
        openGuide(app)
        XCTAssertEqual(tip("locate", app).label, "Nghe mẫu")
        FixtureUI.tap(tip("next", app), in: app)
        expectLocalReply("Ôn tập → Luyện 5 phút", app)
        let words = tip("words", app)
        XCTAssertEqual(words.label, "Luyện từng từ thế nào?")
        FixtureUI.tap(words, in: app)
        expectLocalReply("nói chậm từ khó", app)
        FixtureUI.tap(tip("locate", app), in: app)
        FixtureUI.wait(app.buttons["assistant.close"].firstMatch, until: NSPredicate(format: "exists == false"))
        FixtureUI.reach(app.buttons["audio.sample"].firstMatch, in: app)
        XCTAssertFalse(app.buttons["audio.cancel"].exists, "Finding the sample must not play it.")
    }

    private func openGuide(_ app: XCUIApplication) {
        FixtureUI.tap(app.buttons["assistant.open"].firstMatch, in: app)
        XCTAssertTrue(app.buttons["assistant.settings"].firstMatch.waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["assistant.destination"].exists)
    }

    private func tip(_ key: String, _ app: XCUIApplication) -> XCUIElement {
        app.buttons["assistant.tip." + key].firstMatch
    }

    private func expectLocalReply(_ text: String, _ app: XCUIApplication) {
        let reply = app.staticTexts["assistant.reply.local"].firstMatch
        FixtureUI.wait(reply, until: NSPredicate(format: "exists == true AND label CONTAINS %@", text))
        XCTAssertFalse(app.staticTexts["assistant.status"].exists)
        XCTAssertFalse(app.buttons["assistant.ask"].firstMatch.isEnabled)
        XCTAssertFalse(app.buttons["assistant.stop"].exists)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
    }
}
#endif
