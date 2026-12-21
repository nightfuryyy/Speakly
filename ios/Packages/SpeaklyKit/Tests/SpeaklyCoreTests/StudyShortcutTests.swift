import SpeaklyCore
@testable import SpeaklyFeatures
import Testing

@MainActor @Test func studyShortcutInboxKeepsOnlyTheLatestUntilConsumed() {
    let inbox = StudyShortcutInbox()
    #expect(inbox.consume() == nil)
    inbox.receive(.today)
    inbox.receive(.fiveMinute)
    #expect(inbox.pending == .fiveMinute)
    #expect(inbox.consume() == .fiveMinute)
    #expect(inbox.pending == nil)
    #expect(inbox.consume() == nil)
}

@Test func metricKitReportsUseClosedSupportCodes() {
    #expect(SupportReport.Code(rawValue: "CRASH_REPORTED") == .crash)
    #expect(SupportReport.Code(rawValue: "HANG_REPORTED") == .hang)
}
