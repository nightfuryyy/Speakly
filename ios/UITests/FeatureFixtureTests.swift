import Foundation
import XCTest

/// UI/flow evidence only. The selected Apple-toolchain CI runner must actually execute these.
@MainActor
final class FeatureFixtureTests: XCTestCase {
    private func launch(_ extra: [String] = [], english: Bool = false) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-mockStudio", "-reviewFilesFixture",
                               "-fixtureRun", UUID().uuidString, "-speakly.locale", english ? "en" : "vi"] + extra
        app.launch()
        XCTAssertTrue(app.staticTexts["lesson.prompt"].waitForExistence(timeout: 12))
        return app
    }

    private func tap(_ id: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        FixtureUI.tap(app.buttons[id].firstMatch, in: app, file: file, line: line)
    }

    private func assistantExample(_ title: String, in app: XCUIApplication) {
        let example = app.buttons[title].firstMatch
        let examples = app.buttons["assistant.examples.more"].firstMatch
        if !example.exists && examples.exists { FixtureUI.tap(examples, in: app) }
        FixtureUI.tap(example, in: app)
    }

    private func selectTab(_ index: Int, in app: XCUIApplication) {
        let tab = app.tabBars.buttons.element(boundBy: index)
        XCTAssertTrue(tab.waitForExistence(timeout: 6))
        tab.tap()
    }

    private func openReview(_ app: XCUIApplication) {
        selectTab(2, in: app)
        tap("review.transfer.open", in: app)
        // Wait for the pushed screen before scrolling. At accessibility text sizes the
        // import button sits below a long intro, so search only toward the end.
        let titles = ["Backup and restore", "Sao lưu và khôi phục"]
        let screen = app.navigationBars.matching(NSPredicate(format: "identifier IN %@", titles)).firstMatch
        XCTAssertTrue(screen.waitForExistence(timeout: 12))
        FixtureUI.reach(app.buttons["review.transfer.import.study"].firstMatch, in: app, towardEnd: true)
    }

    private func openStudio(_ app: XCUIApplication) {
        selectTab(1, in: app)
        tap("library.studio", in: app)
    }

    private func chooseReviewFile(_ fixture: String, type: String = "study", in app: XCUIApplication) {
        tap("review.transfer.import." + type, in: app)
        tap("review.fixture.import." + fixture, in: app)
    }

    private func exportSummary(_ app: XCUIApplication, type: String = "study", save: Bool = false) -> String {
        tap("review.transfer.export." + type, in: app)
        tap("review.transfer.save", in: app)
        let result = app.staticTexts["review.fixture.export.summary"]
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        let summary = result.label
        tap("review.fixture.export." + (save ? "save" : "cancel"), in: app)
        let status = app.staticTexts["review.transfer.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 6))
        if !save { tap("review.transfer.cancel", in: app) }
        return summary
    }

    private func confirmRestore(_ app: XCUIApplication, replace: Bool) {
        tap("review.transfer.restore", in: app)
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        // A second confirmation may still be animating after dismissing the first.
        let choice = replace
            ? NSPredicate(format: "identifier == 'review.transfer.replace' OR label == %@", "Thay thế dữ liệu")
            : NSPredicate(format: "label == %@", "Hủy")
        let action = alert.buttons.matching(choice).firstMatch
        FixtureUI.wait(action, until: NSPredicate(format: "exists == true AND enabled == true AND hittable == true"))
        action.tap()
        FixtureUI.wait(alert, until: NSPredicate(format: "exists == false"))
    }

    private func toggle(_ item: XCUIElement, to value: String,
                        file: StaticString = #filePath, line: UInt = #line) {
        let child = item.switches.firstMatch
        if child.exists && child.isHittable { child.tap() } else { item.tap() }
        FixtureUI.wait(item, until: NSPredicate(format: "value == %@", value), file: file, line: line)
    }

    private func enterSpeakingTopic(_ app: XCUIApplication) {
        let value = app.descendants(matching: .any).matching(identifier: "studio.topic").firstMatch
        FixtureUI.reach(value, in: app)
        value.tap()
        value.typeText("Ask a colleague to swap shifts")
    }

    func testW06W07BackupPreviewCancelThenSelectiveRestoreAndExport() {
        let app = launch()
        FixtureUI.bookmark(app) // On a fresh Smoke UUID directory, the first built-in ID is 0-0.
        openReview(app)
        chooseReviewFile("cancel", in: app)
        XCTAssertTrue(app.staticTexts["review.transfer.status"].waitForExistence(timeout: 5))
        chooseReviewFile("valid", in: app)
        tap("review.transfer.cancel", in: app) // Cancel after validation, before touching the store.
        XCTAssertEqual(exportSummary(app), "stars=0-0 rate=- profile=excluded")

        chooseReviewFile("valid", in: app)
        let rate = app.switches["review.transfer.group.speakly-rate"].firstMatch
        FixtureUI.reach(rate, in: app)
        XCTAssertEqual(rate.value as? String, "1")
        toggle(rate, to: "0")
        confirmRestore(app, replace: false)
        XCTAssertTrue(app.buttons["review.transfer.restore"].exists) // Confirmation cancel leaves the preview.
        confirmRestore(app, replace: true)
        XCTAssertTrue(app.staticTexts["review.transfer.status"].waitForExistence(timeout: 8))
        XCTAssertEqual(exportSummary(app, save: true), "stars=0-1 rate=- profile=excluded")
    }

    func testW06W07InvalidFileAndProfileOptInAreIndependent() {
        let app = launch()
        openReview(app)
        chooseReviewFile("invalid", in: app)
        let message = app.staticTexts["review.transfer.status"]
        XCTAssertTrue(message.waitForExistence(timeout: 8))
        XCTAssertTrue(message.label.contains("Không đọc được"))
        XCTAssertFalse(app.buttons["review.transfer.restore"].exists)

        let profile = app.switches["review.transfer.import.profile"].firstMatch
        FixtureUI.reach(profile, in: app)
        XCTAssertEqual(profile.value as? String, "0")
        toggle(profile, to: "1")
        chooseReviewFile("valid", in: app)
        let importedProfile = app.switches["review.transfer.group.speakly-interview-profile"].firstMatch
        FixtureUI.reach(importedProfile, in: app)
        XCTAssertEqual(importedProfile.value as? String, "1")
        confirmRestore(app, replace: true)
        XCTAssertTrue(message.waitForExistence(timeout: 8))

        XCTAssertEqual(exportSummary(app), "stars=0-1 rate=1.25 profile=excluded")
        tap("review.transfer.export.study", in: app)
        let selectedProfile = app.switches["review.transfer.group.speakly-interview-profile"].firstMatch
        FixtureUI.reach(selectedProfile, in: app)
        XCTAssertEqual(selectedProfile.value as? String, "0")
        toggle(selectedProfile, to: "1")
        tap("review.transfer.save", in: app)
        let summary = app.staticTexts["review.fixture.export.summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 8))
        XCTAssertEqual(summary.label, "stars=0-1 rate=1.25 profile=included")
        tap("review.fixture.export.cancel", in: app)
    }

    func testW06W07EmptyRestoreSelectionBlocksReplacementAndCancelPreservesBookmark() {
        let app = launch()
        FixtureUI.bookmark(app)
        openReview(app)
        chooseReviewFile("valid", in: app)
        let stars = app.switches["review.transfer.group.speakly-stars"].firstMatch
        let rate = app.switches["review.transfer.group.speakly-rate"].firstMatch
        let restore = app.buttons["review.transfer.restore"].firstMatch
        FixtureUI.reach(stars, in: app)
        toggle(stars, to: "0")
        FixtureUI.reach(rate, in: app)
        toggle(rate, to: "0")
        FixtureUI.wait(restore, until: NSPredicate(format: "exists == true AND enabled == false"))
        XCTAssertFalse(app.alerts.firstMatch.exists)
        FixtureUI.reach(stars, in: app)
        toggle(stars, to: "1")
        FixtureUI.wait(restore, until: NSPredicate(format: "exists == true AND enabled == true"))
        tap("review.transfer.cancel", in: app)
        XCTAssertEqual(exportSummary(app), "stars=0-0 rate=- profile=excluded")
    }

    func testW06FlashcardsMergeNotReplaceAndReimportIsNoOp() {
        let app = launch()
        openReview(app)
        chooseReviewFile("valid", type: "flashcards", in: app)
        tap("review.transfer.merge", in: app)
        XCTAssertTrue(app.staticTexts["review.transfer.status"].waitForExistence(timeout: 8))
        XCTAssertEqual(exportSummary(app, type: "flashcards"), "cards=1")
        chooseReviewFile("valid", type: "flashcards", in: app)
        let merge = app.buttons["review.transfer.merge"]
        FixtureUI.reach(merge, in: app)
        XCTAssertFalse(merge.isEnabled)
        tap("review.transfer.cancel", in: app)
    }

    func testW29C19NoKeyKeepsOfflineHelpAndDraftWithoutSending() {
        let app = launch(["-mockStudioNoKey"])
        tap("assistant.open", in: app)
        assistantExample("Làm sao để lưu câu trong Luyện nói?", in: app)
        tap("assistant.ask", in: app)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'nút lưu'")).firstMatch
            .waitForExistence(timeout: 6))
        XCTAssertFalse(app.buttons["assistant.openDraft"].exists)

        assistantExample("Tạo 8 thành ngữ B1 về công việc", in: app)
        tap("assistant.ask", in: app)
        let summary = app.staticTexts["assistant.draft.summary"].firstMatch
        FixtureUI.reach(summary, in: app)
        let draft = summary.label
        XCTAssertTrue(draft.contains("B1") && draft.contains("8 mục"))
        tap("assistant.openDraft", in: app)
        XCTAssertTrue(app.navigationBars["Tạo bài luyện với AI"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["studio.generate"].exists)
        let offline = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Chưa cấu hình AI'")).firstMatch
        FixtureUI.reach(offline, in: app)
    }

    func testC18C19AssistantDraftRequiresCorrectingAnOversizedTopicBeforeGeneration() {
        let app = launch(english: true)
        tap("assistant.open", in: app)
        let question = app.descendants(matching: .any).matching(identifier: "assistant.question").firstMatch
        FixtureUI.tap(question, in: app)
        question.typeText("Create 51 B1 idioms about work")
        tap("assistant.ask", in: app)
        FixtureUI.reach(app.staticTexts["assistant.draft.count.invalid"].firstMatch, in: app)
        tap("assistant.openDraft", in: app)
        let invalid = app.staticTexts["studio.count.invalid"].firstMatch
        FixtureUI.reach(invalid, in: app)
        let generate = app.buttons["studio.generate"].firstMatch
        FixtureUI.wait(generate, until: NSPredicate(format: "exists == true AND enabled == false"))
        let count = app.textFields["studio.count"].firstMatch
        FixtureUI.tap(count, in: app)
        XCTAssertEqual(count.value as? String, "51")
        count.typeText(XCUIKeyboardKey.delete.rawValue + "0")
        FixtureUI.wait(count, until: NSPredicate(format: "value == '50'"))
        FixtureUI.wait(invalid, until: NSPredicate(format: "exists == false"))
        FixtureUI.reach(generate, in: app)
        XCTAssertTrue(generate.isEnabled)
        XCTAssertFalse(app.buttons["studio.preview"].exists)
    }

    func testW02C18AssistantEnglishIPADoesNotInventPageContext() {
        let app = launch(english: true)
        tap("assistant.open", in: app)
        let header = app.staticTexts["assistant.header"].firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 6))
        XCTAssertEqual(header.label, "Speakly Assistant")
        assistantExample("Define resilient", in: app)
        tap("assistant.ask", in: app)
        let ipa = app.staticTexts["assistant.ipa"].firstMatch
        FixtureUI.reach(ipa, in: app)
        XCTAssertTrue(ipa.label.contains("/rɪˈzɪliənt/"))
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'You are currently'")).firstMatch.exists)
    }

    func testC18C19AssistantDraftExplicitlyGenerateThenSaveAndReopen() {
        let app = launch()
        func revealFirstIdiom() {
            let reveal = app.buttons["studio.topic.reveal"].firstMatch
            let term = app.staticTexts["cut corners"].firstMatch
            FixtureUI.reach(reveal, in: app)
            XCTAssertFalse(term.exists, "Opening either the preview or the saved exercise starts listen-first.")
            reveal.tap()
            FixtureUI.read(term, in: app)
        }
        tap("assistant.open", in: app)
        assistantExample("Tạo 8 thành ngữ B1 về công việc", in: app)
        tap("assistant.ask", in: app)
        tap("assistant.openDraft", in: app)
        FixtureUI.reach(app.buttons["studio.generate"].firstMatch, in: app)
        XCTAssertFalse(app.buttons["studio.preview"].exists)
        tap("studio.generate", in: app)
        tap("studio.preview", in: app)
        revealFirstIdiom()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap("studio.save", in: app)
        FixtureUI.wait(app.staticTexts["studio.status"],
                       until: NSPredicate(format: "exists == true AND label CONTAINS 'Đã lưu'"))

        app.terminate()
        app.launch() // same fixture-run UUID; AI itself is still session-only
        openStudio(app)
        let saved = app.buttons["studio.savedEntry"].firstMatch
        FixtureUI.reach(saved, in: app)
        XCTAssertTrue(saved.label.contains("Thành ngữ công việc mẫu"))
        saved.tap()
        revealFirstIdiom()
    }

    func testC15C20ErrorShowsNoPreviewAndManualRetryCanSucceed() {
        let app = launch(["-mockStudio503"])
        openStudio(app)
        enterSpeakingTopic(app)
        tap("studio.generate", in: app)
        let status = app.staticTexts["studio.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 8))
        XCTAssertTrue(status.label.contains("HTTP 503"))
        XCTAssertFalse(app.buttons["studio.preview"].exists)
        tap("studio.generate", in: app)
        XCTAssertTrue(app.buttons["studio.preview"].waitForExistence(timeout: 8))
    }

    func testG04W02LargeTextEnglishBackupPreviewRemainsReachable() {
        checkLargeTextPreview(english: true, rotate: false)
    }

    func testG04W02LargeTextVietnameseBackupSurvivesRotation() {
        addTeardownBlock {
            await MainActor.run { XCUIDevice.shared.orientation = .portrait }
        }
        XCUIDevice.shared.orientation = .portrait
        checkLargeTextPreview(english: false, rotate: true)
    }

    private func checkLargeTextPreview(english: Bool, rotate: Bool) {
        let app = launch(["-reviewFixtureLargeText"], english: english)
        openReview(app)
        let title = english ? "Backup and restore" : "Sao lưu và khôi phục"
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 6))
        chooseReviewFile("valid", in: app)
        let stars = app.switches["review.transfer.group.speakly-stars"].firstMatch
        FixtureUI.reach(stars, in: app)
        XCTAssertTrue(stars.label.contains(english ? "Saved sentences" : "Câu đã lưu"))
        if rotate {
            // Rotate with an unsaved edit. A rebuilt preview must not silently
            // reset the selection or strand the user without a cancel button.
            let window = app.windows.firstMatch
            let portrait = window.frame
            XCTAssertLessThan(portrait.width, portrait.height)
            XCTAssertEqual(stars.value as? String, "1")
            toggle(stars, to: "0")
            XCUIDevice.shared.orientation = .landscapeLeft
            XCTAssertTrue(window.wait(for: \.frame.size.width, toEqual: portrait.height, timeout: 8))
            FixtureUI.reach(stars, in: app)
            XCTAssertEqual(stars.value as? String, "0")
            // Cancel is below every group in this Form. Its offscreen frame
            // can still be zero immediately after the landscape transition.
            let cancel = app.buttons["review.transfer.cancel"].firstMatch
            FixtureUI.tap(cancel, in: app, towardEnd: true, within: app.collectionViews.firstMatch)
        } else {
            tap("review.transfer.cancel", in: app)
        }
        let status = app.staticTexts["review.transfer.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 8))
        XCTAssertTrue(status.label.contains(english ? "Nothing was changed" : "Dữ liệu không thay đổi"))
    }

    func testC15C20StopPreventsAStaleLesson() {
        let app = launch(["-mockStudioSlow"])
        openStudio(app)
        enterSpeakingTopic(app)
        tap("studio.generate", in: app)
        tap("studio.cancel", in: app)
        let status = app.staticTexts["studio.status"]
        XCTAssertTrue(status.waitForExistence(timeout: 8))
        XCTAssertTrue(status.label.contains("Đã dừng"))
        XCTAssertFalse(app.buttons["studio.preview"].exists)
        FixtureUI.wait(app.buttons["studio.generate"], until: NSPredicate(format: "exists == true AND enabled == true"))
    }
}
