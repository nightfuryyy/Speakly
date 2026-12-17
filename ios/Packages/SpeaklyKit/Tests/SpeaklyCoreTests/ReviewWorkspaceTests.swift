import Foundation
import SpeaklyCore
import SpeaklyServices
import Testing

private var publicIndex: URL {
    let folder = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { url, _ in url.deletingLastPathComponent() }
    return folder.appendingPathComponent("Generated/Review/index.json")
}

@Test func bookmarksAndGradesSurviveReopeningAcrossTabs() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let database = ReviewSnapshotStore(directory: directory)
    let workspace = LocalReviewWorkspace(catalogURL: publicIndex, store: database)
    let fresh = try await workspace.open()
    #expect(fresh.sentences.isEmpty)
    #expect(fresh.starterIDs.count == 28)
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    let saved = try await workspace.save(.toggle("0-2"), revision: fresh.revision)
    #expect(saved.due(.sentence, now: now).first?.front == "A medium, please.")
    let graded = try await workspace.save(.grade(.sentence, "0-2", .again, now.timeIntervalSince1970 * 1000),
                                          revision: saved.revision)
    #expect(graded.due(.sentence, now: now).isEmpty)
    #expect(graded.due(.sentence, now: now.addingTimeInterval(600)).count == 1)
    let current = try await workspace.save(.grade(.flashcard, "starter-0-0", .easy, now.timeIntervalSince1970 * 1000),
                                           revision: graded.revision)
    #expect(current.due(.flashcard, now: now).count == 27)
    await #expect(throws: ReviewDataError.staleRevision) {
        try await workspace.save(.toggle("0-2"), revision: saved.revision)
    }
    let day = SpeakingStats.localDay(now)
    let practised = try await workspace.save(.practice("0-2", day), revision: current.revision)
    _ = try await workspace.save(.practice("0-2", day), revision: practised.revision)
    let restarted = LocalReviewWorkspace(catalogURL: publicIndex, store: database)
    let reopened = try await restarted.open()
    #expect(reopened.stats.days[day] == 2)
    #expect(reopened.stats.done == ["0-2"])
    #expect(reopened.stars == ["0-2"])
    #expect(reopened.deck.schedule["starter-0-0"]?.days == 3)
}

@Test func missingRemoteRowsAreKeptButNeverMatchedToLocalSlots() throws {
    let index = try ReviewCatalog.decode(Data(contentsOf: publicIndex))
    var imported = WebStudyBackup()
    try imported.setGroup("speakly-stars", value: ["topic:remote-7:19", "0-2", "0-2"])
    let page = try ReviewPage(imported, catalog: index, revision: nil, recovered: false)
    #expect(page.sentences.map(\.id) == ["0-2"])
    let removed = try page.applying(.toggle("0-2"), to: imported)
    let remaining = try removed.group("speakly-stars", as: [String].self)
    #expect(remaining == ["topic:remote-7:19"])
    #expect(throws: ReviewDataError.invalidEntry) {
        try page.applying(.toggle("22-0"), to: imported)
    }
}

@Test func reviewIgnoresBadSlotAndDuplicateUserCardIDs() throws {
    let original = try Data(contentsOf: publicIndex)
    let index = try ReviewCatalog.decode(original)
    let bad = String(decoding: original, as: UTF8.self).replacingOccurrences(of: "\"0-2\"", with: "\"0-3\"")
    #expect(throws: ReviewDataError.invalidDocument) {
        try ReviewCatalog.decode(Data(bad.utf8))
    }
    let first = ReviewCard(id: "mine", front: "Hello", back: "Xin chào")
    var study = WebStudyBackup()
    var deck = ReviewDeck()
    try deck.upsert(first)
    try study.updateDeck(deck)
    let page = try ReviewPage(study, catalog: index, revision: nil, recovered: false)
    #expect(throws: ReviewDataError.duplicateCard) {
        try page.applying(.upsert(ReviewCard(id: "new", front: "Hello!", back: "Xin chào")), to: study)
    }
    let deleted = try page.applying(.delete(first.id), to: study)
    let cards = try deleted.deck().cards
    #expect(cards.isEmpty)
}
