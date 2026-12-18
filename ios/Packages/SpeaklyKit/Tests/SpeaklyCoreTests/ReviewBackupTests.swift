import Foundation
import SpeaklyCore
@testable import SpeaklyServices
import Testing

private func webFixture() throws -> Data {
    let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { url, _ in url.deletingLastPathComponent() }
    return try Data(contentsOf: root.appendingPathComponent("Fixtures/review-web.json"))
}

private func webEnvelope(_ groups: [String: Any]) throws -> Data {
    try JSONSerialization.data(withJSONObject: ["format": "speakly-backup-1", "data": groups] as [String: Any])
}

private func nativeStudy() throws -> WebStudyBackup {
    var study = WebStudyBackup()
    try study.setGroup("speakly-rate", value: 1.25)
    try study.setGroup("speakly-stars", value: ["0-0", "topic:remote-7:19"])
    try study.gradeSentence(id: "0-0", .good, nowMS: 1_700_000_000_000)
    var deck = ReviewDeck()
    try deck.upsert(ReviewCard(id: "one", front: "How much?", back: "Bao nhiêu?"))
    try deck.grade(id: "one", .easy, nowMS: 1_700_000_000_000)
    try study.updateDeck(deck)
    return study
}

private func compareGroups(_ lhs: WebStudyBackup, _ rhs: WebStudyBackup) throws {
    #expect(lhs.includedGroups == rhs.includedGroups)
    let epoch = Date(timeIntervalSince1970: 0)
    let a = try lhs.export(at: epoch, includeProfile: true)
    let b = try rhs.export(at: epoch, includeProfile: true)
    #expect(a == b)
}

@Test func reviewWireRoundTrip() throws {
    let bytes = try webFixture()
    let all = try WebStudyBackup.read(bytes, includeProfile: true)
    #expect(Set(all.includedGroups) == WebStudyBackup.groupNames)
    let filtered = try WebStudyBackup.read(bytes)
    #expect(filtered.includedGroups.count == 10)
    #expect(filtered.skippedInterviewProfile && filtered.skippedGroupCount == 1)
    let withoutProfile = try all.export()
    let withProfile = try all.export(includeProfile: true)
    try compareGroups(filtered, WebStudyBackup.read(withoutProfile, includeProfile: true))
    try compareGroups(all, WebStudyBackup.read(withProfile, includeProfile: true))
    let deck = try all.deck()
    #expect(deck.cards.first?.front == "A coffee, please.")
    var imported = ReviewDeck()
    let result = try imported.mergeCards(deck.cardFile(), starterIDs: ["starter-0-0"], newID: { "two" })
    #expect(result.added == 1 && result.restored == 2)
    #expect(imported.schedule["two"] == deck.schedule["owner-test"])
    let repeated = try imported.mergeCards(deck.cardFile(), starterIDs: ["starter-0-0"])
    #expect(repeated.added == 0 && repeated.restored == 0)
    let native = try nativeStudy()
    try compareGroups(native, WebStudyBackup.read(native.export()))
    if let path = ProcessInfo.processInfo.environment["SPEAKLY_REVIEW_PROOF"] {
        let root = URL(fileURLWithPath: path, isDirectory: true)
        try withoutProfile.write(to: root.appendingPathComponent("filtered.json"))
        try withProfile.write(to: root.appendingPathComponent("profile.json"))
        try native.export().write(to: root.appendingPathComponent("native.json"))
        try deck.cardFile().write(to: root.appendingPathComponent("cards.json"))
    }
}

@Test func reviewReturnedFromWeb() throws {
    guard let path = ProcessInfo.processInfo.environment["SPEAKLY_REVIEW_PROOF"] else { return }
    let file = URL(fileURLWithPath: path).appendingPathComponent("web-return.json")
    try compareGroups(nativeStudy(), WebStudyBackup.read(Data(contentsOf: file)))
    try Data("verified".utf8).write(to: file.deletingLastPathComponent().appendingPathComponent("returned-ok"))
}

@Test func rejectsInvalidOrOverbroadStudyImports() throws {
    let reduced = try WebStudyBackup.read(webEnvelope([
        "speakly-stars": ["0-0"], "speakly-api": ["private-placeholder"], "transcript": "never copy",
    ]))
    #expect(reduced.skippedGroupCount == 2)
    let exported = try reduced.export()
    #expect(!String(decoding: exported, as: UTF8.self).contains("placeholder"))
    let cases: [[String: Any]] = [
        ["speakly-stats": ["days": ["2026-1-5": true], "done": []] as [String: Any]],
        ["speakly-stars": ["22-0"]], ["speakly-review": ["0-0": ["days": 181, "dueAt": 9]]],
        ["speakly-rate": true], ["speakly-drills": ["__proto__"]],
        ["speakly-five-minute": ["reviews": ["id": "2026-2-9"]]],
        ["speakly-dictation": [["score": 88, "dialogue": 1]]],
        ["speakly-library-filters": ["query": "test", "privateKey": "not allowed"]],
        ["speakly-interview-profile": ["trackId": "general"]],
        ["speakly-flashcards": ["cards": [], "schedule": ["id": ["days": 121, "dueAt": 0]]] as [String: Any]],
    ]
    for groups in cases {
        let data = try webEnvelope(groups)
        #expect(throws: ReviewDataError.self) { _ = try WebStudyBackup.read(data) }
    }
    #expect(throws: ReviewDataError.fileTooLarge) {
        _ = try WebStudyBackup.read(Data(count: WebStudyBackup.maximumBytes + 1))
    }
    var native = try nativeStudy()
    #expect(throws: ReviewDataError.self) { try native.setGroup("token", value: "not allowed") }
    let after = native.applying(reduced)
    #expect(try after.group("speakly-stars", as: [String].self) == ["0-0"])
    let originalDeck = try native.deck()
    #expect(try after.deck() == originalDeck)
}

@Test func webReviewCadenceAndDSTBoundaries() throws {
    let now = 1_700_000_000_000.0
    let past = try ReviewInterval(days: 3, dueAt: now)
    let reset = try ReviewInterval.next(.sentence, grade: .again, previous: past, nowMS: now)
    #expect(reset.days == 0 && reset.dueAt == now + 600_000)
    let sentence = try ReviewInterval.next(.sentence, grade: .easy, previous: past, nowMS: now)
    let card = try ReviewInterval.next(.flashcard, grade: .easy, previous: past, nowMS: now)
    let sentenceDate: Double = now + 8 * 86_400_000
    let cardDate: Double = now + 9 * 86_400_000
    #expect(sentence.days == 8)
    #expect(sentence.dueAt == sentenceDate)
    #expect(card.days == 9)
    #expect(card.dueAt == cardDate)
    let long = try ReviewInterval(days: 120, dueAt: 1)
    #expect(try ReviewInterval.next(.flashcard, grade: .good, previous: long, nowMS: now).days == 120)
    #expect(try ReviewInterval.next(.sentence, grade: .good, previous: long, nowMS: now).days == 180)
    let queue = ReviewInterval.queue(["a", "a", "b", "unknown", "c"], schedule: ["a": past, "b": reset],
                                     nowMS: now, available: ["a", "b", "c"])
    #expect(queue == ["a", "c"])
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
    // 2026-03-08 in New York lasts 23 hours. The next local midnight must be excluded.
    let before = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 12)))
    let lower = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 8)))
    let start = lower.timeIntervalSince1970 * 1_000
    let schedule = [
        "start": try ReviewInterval(days: 1, dueAt: start),
        "last": try ReviewInterval(days: 1, dueAt: start + 23 * 3_600_000 - 1),
        "next": try ReviewInterval(days: 1, dueAt: start + 23 * 3_600_000),
    ]
    #expect(ReviewInterval.tomorrowCount(Array(schedule.keys), schedule: schedule,
                                         now: before, calendar: calendar) == 2)
}

@Test func editsDoNotOrphanOrClobberSchedules() throws {
    var deck = ReviewDeck()
    try deck.upsert(ReviewCard(id: "one", front: "I’m here", back: "Tôi ở đây."))
    try deck.grade(id: "one", .good, nowMS: 100)
    #expect(throws: ReviewDataError.duplicateCard) {
        try deck.upsert(ReviewCard(id: "two", front: "I'M   HERE!", back: "Tôi ở đây"))
    }
    try deck.upsert(ReviewCard(id: "one", front: "I am here.", back: "Tôi ở đây."))
    #expect(deck.cards.count == 1 && deck.schedule["one"]?.days == 1)
    let before = deck
    let invalid = Data(#"{"format":"speakly-cards-1","cards":[{"id":"a","front":"hi","back":" "}],"schedule":{}}"#.utf8)
    #expect(throws: ReviewDataError.self) { _ = try deck.mergeCards(invalid, starterIDs: []) }
    #expect(deck == before)
    deck.remove(id: "one")
    #expect(deck.cards.isEmpty && deck.schedule.isEmpty)
}

@Test func interruptedReviewSnapshotPublishesOnlyWholeGenerations() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let baseline = ReviewSnapshotStore(directory: directory)
    let old = try nativeStudy()
    let new = try WebStudyBackup.read(webFixture())
    let first = try await baseline.commit(old, replacing: nil)
    for point in [ReviewSnapshotStore.Checkpoint.staged, .beforePublication, .afterPublication] {
        let store = ReviewSnapshotStore(directory: directory) { checkpoint in
            if checkpoint == point { throw CocoaError(.fileWriteOutOfSpace) }
        }
        await #expect(throws: CocoaError.self) {
            _ = try await store.commit(new, replacing: first.revision)
        }
        let reopened = try await ReviewSnapshotStore(directory: directory).read()
        try compareGroups(reopened.study, point == .afterPublication ? new : old)
    }
    await #expect(throws: ReviewDataError.staleRevision) {
        _ = try await baseline.commit(old, replacing: first.revision)
    }
    let last = try await baseline.read()
    let id = try #require(last.revision)
    let corrupt = directory.appendingPathComponent("SpeaklyReview-v1").appendingPathComponent(id.uuidString + ".json")
    try Data("broken".utf8).write(to: corrupt)
    let recovered = try await baseline.read()
    #expect(recovered.recoveredPrevious && recovered.revision == first.revision)
    try compareGroups(recovered.study, old)
}

@Test func reviewGenerationCleanupIgnoresLookalikeFoldersAndLinks() async throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? fm.removeItem(at: root) }
    let store = ReviewSnapshotStore(directory: root)
    let data = try nativeStudy()
    let first = try await store.commit(data, replacing: nil)
    let folder = root.appendingPathComponent("SpeaklyReview-v1", isDirectory: true)
    let other = folder.appendingPathComponent(UUID().uuidString + ".json", isDirectory: true)
    try fm.createDirectory(at: other, withIntermediateDirectories: false)
    let source = other.appendingPathComponent("keep")
    try Data([2]).write(to: source)
    let link = folder.appendingPathComponent(UUID().uuidString + ".json")
    try fm.createSymbolicLink(at: link, withDestinationURL: source)
    let next = try await store.commit(data, replacing: first.revision)
    _ = try await store.commit(data, replacing: next.revision)
    let retired = try #require(first.revision)
    #expect(!fm.fileExists(atPath: folder.appendingPathComponent(retired.uuidString + ".json").path))
    #expect(try Data(contentsOf: source) == Data([2]))
    #expect(fm.fileExists(atPath: link.path))
}
