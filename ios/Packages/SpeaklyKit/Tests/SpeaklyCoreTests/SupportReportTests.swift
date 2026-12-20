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

@Test func supportHistorySurvivesRelaunchAndNotesOnlyForegroundEnds() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let first = SupportLog()
    first.open(directory: directory)
    #expect(first.current.isEmpty)
    first.record(.live, at: Date(timeIntervalSince1970: 20))
    first.record(AIFailure(.cancelled))
    first.record(AIFailure(.timeout))

    // The run ended while still in the foreground: the marker remains.
    let second = SupportLog()
    second.open(directory: directory)
    let history = second.current.history
    #expect(history.contains("1970-01-01T00:00:20Z LIVE_STOPPED"))
    #expect(history.contains("AI_NETWORK_UNAVAILABLE"))
    #expect(!history.contains("cancel"))
    #expect(history.components(separatedBy: "PREVIOUS_SESSION_NOT_CLOSED").count == 2)

    // Moving to the background removes the marker, so the next launch adds nothing.
    second.sessionActive(false)
    let third = SupportLog()
    third.open(directory: directory)
    #expect(third.current.history.components(separatedBy: "PREVIOUS_SESSION_NOT_CLOSED").count == 2)
    third.sessionActive(false)

    // A damaged or edited history can never introduce free text or unknown codes.
    let file = directory.appendingPathComponent("Diagnostics/support-history.txt")
    try Data("2020-01-01T00:00:00Z LIVE_STOPPED\nprivate words\n2020-01-01T00:00:00Z NOT_A_CODE\n".utf8).write(to: file)
    let fourth = SupportLog()
    fourth.open(directory: directory)
    #expect(fourth.current.history == "2020-01-01T00:00:00Z LIVE_STOPPED")
    fourth.clear()
    let fifth = SupportLog()
    fifth.open(directory: directory)
    #expect(!fifth.current.history.contains("LIVE_STOPPED"))
}
