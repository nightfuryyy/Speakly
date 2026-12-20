import Foundation
@testable import SpeaklyCore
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
    #expect(fresh.reviewCounts(now: now).cards == 0)
    let saved = try await workspace.save(.toggle("0-2"), revision: fresh.revision)
    #expect(saved.due(.sentence, now: now).first?.front == "A medium, please.")
    let graded = try await workspace.save(.grade(.sentence, "0-2", .again, now.timeIntervalSince1970 * 1000),
                                          revision: saved.revision)
    #expect(graded.due(.sentence, now: now).isEmpty)
    #expect(saved.firstDeadline(.sentence) == nil)
    #expect(saved.reviewCounts(now: now).sentences == 1)
    #expect(graded.reviewCounts(now: now).sentences == 0)
    #expect(graded.reviewCounts(now: now.addingTimeInterval(600)).sentences == 1)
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
    // Re-grade a user card without rewriting its text, then bypass both caches.
    let previous = try await workspace.open()
    let custom = ReviewCard(id: "own", front: "A \"quote\"\n☕", back: "Cà phê")
    let added = try await workspace.save(.upsert(custom), revision: previous.revision)
    let addedSnapshot = try await database.read()
    let cardBytes = try #require(addedSnapshot.study.reviewCardBytes)
    let changed = try await workspace.save(.grade(.flashcard, "own", .good, now.timeIntervalSince1970 * 1000),
                                            revision: added.revision)
    _ = try await workspace.save(.pace(.half), revision: changed.revision)
    let reopenedStore = ReviewSnapshotStore(directory: directory)
    let restarted = LocalReviewWorkspace(catalogURL: publicIndex, store: reopenedStore)
    let reopened = try await restarted.open()
    #expect(try await reopenedStore.read().study.reviewCardBytes == cardBytes)
    #expect(reopened.deck.cards == added.deck.cards)
    #expect(reopened.deck.schedule["own"]?.days == 1)
    #expect(reopened.pace == .half)
    #expect(reopened.stats.days[day] == 2)
    #expect(reopened.stats.done == ["0-2"])
    #expect(reopened.stars == ["0-2"])
    #expect(reopened.deck.schedule["starter-0-0"]?.days == 3)
}

@Test func bundledSearchRowsRemainReadableWithoutAPersonalReviewPage() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ReviewSnapshotStore(directory: directory)
    let healthy = LocalReviewWorkspace(catalogURL: publicIndex, store: store)
    let normalPage = try await healthy.open()
    let normalRows = try await healthy.bundledSearchRows()
    #expect(normalRows == normalPage.catalog.rows)
    #expect(normalRows.count == 176)
    let expected = try #require(normalRows.first(where: { $0.id == "0-1" }))
    #expect(expected.front == "What sizes do you have?")
    #expect(expected.back == "Quán có những cỡ nào ạ?")
    #expect(normalPage.revision == nil)

    let folder = directory.appendingPathComponent("SpeaklyReview-v1", isDirectory: true)
    let manifest = folder.appendingPathComponent("index.json")
    let unsupported = try JSONSerialization.data(withJSONObject: ["version": 2, "current": UUID().uuidString])
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try unsupported.write(to: manifest)
    let cold = LocalReviewWorkspace(catalogURL: publicIndex, store: store)
    await #expect(throws: ReviewDataError.unsupportedVersion) { _ = try await cold.open() }

    let offlineRows = try await cold.bundledSearchRows()
    #expect(offlineRows == normalRows)
    await #expect(throws: ReviewDataError.unsupportedVersion) { _ = try await cold.open() }
    let preserved = try Data(contentsOf: manifest)
    let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    #expect(preserved == unsupported)
    #expect(files == ["index.json"])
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

@Test func realOverdueCardsPrecedeNewStartersAndNeverCountAsNew() throws {
    let catalog = try ReviewCatalog.decode(Data(contentsOf: publicIndex))
    let now = Date(timeIntervalSince1970: 1_702_000_000)
    var study = WebStudyBackup()
    var deck = ReviewDeck()
    try deck.upsert(ReviewCard(id: "user-a", front: "A", back: "Một"))
    try deck.upsert(ReviewCard(id: "user-b", front: "B", back: "Hai"))
    try deck.grade(id: "user-b", .again, nowMS: now.timeIntervalSince1970 * 1_000 - 600_000)
    try deck.grade(id: "starter-0-0", .good, nowMS: now.timeIntervalSince1970 * 1_000,
                   starterIDs: Set(catalog.starters.map(\.id)))
    try study.updateDeck(deck)
    let page = try ReviewPage(study, catalog: catalog, revision: nil, recovered: false)
    let summary = page.queue(.flashcard).summary(now: now)
    #expect(summary.first?.id == "user-b")
    #expect(page.queue(.flashcard, deck: .starter).summary(now: now).dueCount == 0)
    #expect(page.queue(.flashcard).summary(now: now, skipping: ["user-b"]).dueCount == 0)
    #expect(page.reviewCounts(now: now).cards == 1)
    #expect(summary.dueCount == 1 && summary.newCount == 28)
    #expect(page.due(.flashcard, now: now)[1].id == "user-a")
}

@Test func reviewSearchIsPagedAccentFriendlyAndNeverReusesStaleHits() async throws {
    let catalog = try ReviewCatalog.decode(Data(contentsOf: publicIndex))
    var study = WebStudyBackup()
    try study.setGroup("speakly-stars", value: catalog.rows.map(\.id))
    let page = try ReviewPage(study, catalog: catalog, revision: nil, recovered: false)
    let search = ReviewSearchIndex()
    func request(_ text: String, start: Int = 0) -> ReviewSearchRequest {
        ReviewSearchRequest(page: page, kind: .sentence, needle: text, offset: start)
    }
    let one = try await search.result(request(""), in: page)
    let two = try await search.result(request("", start: 40), in: page)
    #expect(one.total == 176 && one.cards.count == 40)
    #expect(two.cards.first == catalog.rows[40])
    let first = try await search.result(request("MEDIUM"), in: page)
    #expect(first.cards.contains { $0.id == "0-2" })
    let vietnamese = try await search.result(request("cho"), in: page)
    #expect(!vietnamese.cards.isEmpty)
    let builds = await search.buildCount
    #expect(builds == 1)
    let next = try ReviewPage(WebStudyBackup(), catalog: catalog, revision: nil, recovered: false)
    let old = request("cho")
    await #expect(throws: ReviewDataError.staleRevision) {
        _ = try await search.result(old, in: next)
    }
    let empty = try await search.result(ReviewSearchRequest(page: next, kind: .sentence, needle: "cho", offset: 0), in: next)
    #expect(empty.total == 0)
}

@Test func originResolvesEachKnownSentenceAndStarterButNotLookalikes() throws {
    let catalog = try ReviewCatalog.decode(Data(contentsOf: publicIndex))
    let path = publicIndex.deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Learning/library.json")
    let learning = try LearningCatalog.decode(Data(contentsOf: path))
    var study = WebStudyBackup()
    try study.setGroup("speakly-stars", value: catalog.rows.map(\.id))
    let page = try ReviewPage(study, catalog: catalog, revision: nil, recovered: false)
    for card in catalog.rows {
        let route = try #require(page.source(of: card, kind: .sentence))
        let hit = try #require(route.locate(in: learning))
        #expect(hit.deck.cards[hit.index].text == card.front)
        #expect(page.source(of: card, kind: .flashcard) == nil)
    }
    for card in catalog.starters {
        let route = try #require(page.source(of: card, kind: .flashcard))
        #expect(route.locate(in: learning) != nil)
    }
}

// Generated in memory, never written to the app, repository or test artifacts.
// Record timings rather than gating success on the speed of the shared runner.
@Test func largeBackupSearchUsesOneOffUIIndexAndReturnsAPageOfStableHits() async throws {
    let catalog = try ReviewCatalog.decode(Data(contentsOf: publicIndex))
    var wire = Data(#"{"format":"speakly-backup-1","data":{"speakly-flashcards":{"schedule":{},"cards":["#.utf8)
    wire.reserveCapacity(WebStudyBackup.maximumBytes)
    let front = String(repeating: "a", count: 380)
    let back = String(repeating: "á", count: 340)
    for index in 0..<17_200 {
        if index != 0 { wire.append(44) }
        wire.append(contentsOf: #"{"id":"c-\#(index)","front":"\#(front) reference \#(index)","back":"Đồng \#(back) cột \#(index)."}"#.utf8)
    }
    wire.append(contentsOf: "]}}}".utf8)
    try #require(wire.count > 19_000_000 && wire.count < WebStudyBackup.maximumBytes)
    let page = try ReviewPage(WebStudyBackup.read(wire), catalog: catalog, revision: nil, recovered: false)
    let index = ReviewSearchIndex()
    func query(_ needle: String, offset: Int = 0) -> ReviewSearchRequest {
        ReviewSearchRequest(page: page, kind: .flashcard, needle: needle, offset: offset)
    }
    let clock = ContinuousClock()
    let start = clock.now
    let initial = try await index.result(query("reference "), in: page)
    let loaded = clock.now
    let refined = try await index.result(query("DONG "), in: page)
    let filtered = clock.now
    let last = try await index.result(query("cot 17199."), in: page)
    let finished = clock.now
    print("Synthetic review search: bytes=\(wire.count), index+first=\(start.duration(to: loaded)), second=\(loaded.duration(to: filtered)), final=\(filtered.duration(to: finished))")
    #expect(initial.cards.count == ReviewSearchRequest.pageSize)
    #expect(refined.cards.count == ReviewSearchRequest.pageSize)
    #expect(last.cards.map(\.id) == ["c-17199"])
    #expect(last.total == 1)
    let builds = await index.buildCount
    #expect(builds == 1)
}

@MainActor
@Test func savedHistoryCannotDiscardPendingPracticeOrToggleImportedStars() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ReviewSnapshotStore(directory: directory)
    let workspace = LocalReviewWorkspace(catalogURL: publicIndex, store: store)
    let model = ReviewModel(storage: workspace)
    model.refresh()
    try await waitForReview(model)
    // A separate screen just wrote dictation history. This revision cannot
    // silently drop a recording or lose the new score.
    let raw = Data(#"{"format":"speakly-backup-1","data":{"speakly-dictation":[{"score":87,"dialogue":true}]}}"#.utf8)
    let data = try WebStudyBackup.read(raw)
    _ = try await store.commit(data, replacing: nil)
    model.change(.practice("0-3", "2026-12-17"))
    model.change(.toggle("0-3"))
    try await waitForReview(model)
    let saved = try await store.read()
    #expect(model.issue == nil)
    #expect(model.page?.stars == ["0-3"])
    #expect(model.page?.stats.done == ["0-3"])
    #expect(saved.study.includedGroups.contains("speakly-dictation"))
    // Conversely a concurrent explicit restore of stars is a real conflict.
    var replacement = saved.study
    try replacement.setGroup("speakly-stars", value: ["0-2"])
    _ = try await store.commit(replacement, replacing: saved.revision)
    model.change(.toggle("0-2"))
    try await waitForReview(model)
    #expect(model.issue == .staleRevision)
    #expect(model.page?.stars == ["0-2"])
}

@Test func aReadingOrInterviewTurnOnlyChangesStudyDays() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let workspace = LocalReviewWorkspace(catalogURL: publicIndex, store: ReviewSnapshotStore(directory: directory))
    let first = try await workspace.open()
    let day = SpeakingStats.localDay(Date())
    let recorded = try await workspace.save(.practice(nil, day), revision: first.revision)
    #expect(recorded.stats.days[day] == 1)
    #expect(recorded.stats.done.isEmpty)
}

@Test func deckScopeAndSessionSkipNeverWriteGradesOrDueDates() throws {
    let catalog = try ReviewCatalog.decode(Data(contentsOf: publicIndex))
    var deck = ReviewDeck()
    try deck.upsert(ReviewCard(id: "my-a", front: "A", back: "First"))
    try deck.upsert(ReviewCard(id: "my-b", front: "B", back: "Second"))
    var backup = WebStudyBackup()
    try backup.updateDeck(deck)
    let page = try ReviewPage(backup, catalog: catalog, revision: nil, recovered: false)
    let now = Date()
    let mine = page.queue(.flashcard, deck: .personal)
    #expect(mine.summary(now: now).total == 2)
    #expect(mine.summary(now: now, skipping: ["my-a"]).first?.id == "my-b")
    #expect(mine.summary(now: now, skipping: ["my-a", "my-b"]).total == 0)
    #expect(mine.summary(now: now).first?.id == "my-a")
    #expect(page.queue(.flashcard, deck: .starter).summary(now: now).total == 28)
    #expect(page.queue(.flashcard).summary(now: now).total == 30)
    #expect(try backup.deck().schedule.isEmpty)
}
