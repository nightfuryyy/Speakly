import Foundation
import SpeaklyCore
import SpeaklyServices
import SpeaklyFeatures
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
    #expect(fresh.firstDeadline(.flashcard) == nil)
    let now = Date(timeIntervalSince1970: 1_700_000_000)
    let saved = try await workspace.save(.toggle("0-2"), revision: fresh.revision)
    #expect(saved.due(.sentence, now: now).first?.front == "A medium, please.")
    let graded = try await workspace.save(.grade(.sentence, "0-2", .again, now.timeIntervalSince1970 * 1000),
                                          revision: saved.revision)
    #expect(graded.due(.sentence, now: now).isEmpty)
    #expect(saved.firstDeadline(.sentence) == nil)
    #expect(graded.firstDeadline(.sentence) == now.addingTimeInterval(600))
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

@MainActor
@Test func practicesDuringOpeningAndBookmarkSaveUseFreshRevisions() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let storage = LocalReviewWorkspace(catalogURL: publicIndex, store: ReviewSnapshotStore(directory: directory))
    let model = ReviewModel(storage: storage)
    let day = "2026-12-17"
    // Synchronous calls on MainActor guarantee the first task has not yet
    // completed, without relying on a fixed delay or an actual slow disk.
    model.refresh()
    model.change(.practice("0-3", day))
    try await waitForReview(model)
    #expect(model.page?.stats.days[day] == 1)
    model.change(.toggle("0-3"))
    model.change(.practice("0-3", day))
    model.change(.practice("0-4", day))
    model.refresh()
    try await waitForReview(model)
    let reopened = try await storage.open()
    #expect(reopened.stars == ["0-3"])
    #expect(reopened.stats.days[day] == 3)
    #expect(reopened.stats.done == ["0-3", "0-4"])
    #expect(model.issue == nil)
}

@MainActor private func waitForReview(_ model: ReviewModel) async throws {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: .seconds(8))
    while model.saving && clock.now < deadline {
        try await Task.sleep(for: .milliseconds(10))
    }
    try #require(!model.saving)
}

@Test func samplePaceRoundTripsThroughWebBackupsWithoutTouchingBookmarks() throws {
    let index = try ReviewCatalog.decode(Data(contentsOf: publicIndex))
    var state = WebStudyBackup()
    try state.setGroup("speakly-stars", value: ["2-5"])
    let empty = try ReviewPage(state, catalog: index, revision: nil, recovered: false)
    #expect(empty.pace == .normal)
    #expect(SamplePace.allCases.map(\.rawValue) == [0.5, 0.75, 1, 1.25])
    for pace in SamplePace.allCases {
        let next = try empty.applying(.pace(pace), to: state)
        let restored = try WebStudyBackup.read(next.export(includeProfile: false))
        let page = try ReviewPage(restored, catalog: index, revision: nil, recovered: false)
        #expect(page.pace == pace)
        #expect(page.stars == ["2-5"])
    }
}


private actor DelayedPracticeWrites: ReviewWorkspace {
    let wrapped: any ReviewWorkspace
    init(_ wrapped: any ReviewWorkspace) { self.wrapped = wrapped }
    func open() async throws -> ReviewPage { try await wrapped.open() }
    func save(_ change: ReviewChange, revision: UUID?) async throws -> ReviewPage {
        if case .practice = change { try await Task.sleep(for: .milliseconds(70)) }
        return try await wrapped.save(change, revision: revision)
    }
}

@MainActor
@Test func bookmarkPressedDuringDelayedPracticeIsCommittedOnTheNewRevision() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let storage = LocalReviewWorkspace(catalogURL: publicIndex, store: ReviewSnapshotStore(directory: directory))
    let model = ReviewModel(storage: DelayedPracticeWrites(storage))
    model.refresh()
    try await waitForReview(model)
    model.change(.practice("0-2", "2026-12-17"))
    model.change(.toggle("0-2"))
    model.change(.practice("0-2", "2026-12-17"))
    model.change(.pace(.normal))
    try await waitForReview(model)
    let page = try await storage.open()
    #expect(model.issue == nil)
    #expect(page.stars == ["0-2"])
    #expect(page.stats.days["2026-12-17"] == 2)
}
