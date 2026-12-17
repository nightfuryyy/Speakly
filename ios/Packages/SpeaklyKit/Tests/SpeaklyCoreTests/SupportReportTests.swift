import Foundation
import SpeaklyCore
import Testing

@Test func supportPreviewCannotIncludeUnknownErrorFields() {
    var report = SupportReport()
    report.append(.init(.invalidGroup("sensitive-name")))
    report.append(.init(.microphoneDenied))
    let masked = report.preview(version: "2.3\nprivate", build: "n/a",
                                commit: "not-an-app-commit", system: "device name")
    #expect(masked.hasPrefix("Speakly ? (?) · ? · iOS ?\n"))
    #expect(!masked.contains("sensitive-name"))
    #expect(masked.contains("REVIEW_STORAGE"))
    #expect(masked.contains("MIC_DENIED"))
}

@Test func supportListIsBoundedAndCanBeCleared() {
    var report = SupportReport()
    report.append(.conflict, at: Date(timeIntervalSince1970: 0))
    for _ in 0..<24 { report.append(.silent, at: Date(timeIntervalSince1970: 10)) }
    let text = report.preview(version: "0.2.0", build: "19",
                              commit: String(repeating: "a", count: 40), system: "17.4")
    #expect(text.split(separator: "\n").count == 25)
    #expect(text.contains("1970-01-01T00:00:10Z SPEECH_NOT_DETECTED"))
    #expect(!text.contains("REVIEW_CHANGED"))
    #expect(text.contains("aaaaaaaaaaaa"))
    report.clear()
    #expect(report.isEmpty)
}
