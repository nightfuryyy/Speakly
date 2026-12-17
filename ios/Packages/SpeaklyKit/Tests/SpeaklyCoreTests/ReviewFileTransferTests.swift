import Foundation
import SpeaklyCore
import SpeaklyServices
import Testing

private func transferScratch() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
    return url
}

private func sampleImport(_ directory: URL) throws -> URL {
    let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { url, _ in url.deletingLastPathComponent() }
    let source = root.appendingPathComponent("Fixtures/review-web.json")
    let destination = directory.appendingPathComponent("study.json")
    try FileManager.default.copyItem(at: source, to: destination)
    return destination
}

@Test func filesPreviewDoesNotChangeStateAndOnlyChosenGroupsRestore() async throws {
    let directory = try transferScratch()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ReviewSnapshotStore(directory: directory)
    var prior = WebStudyBackup()
    try prior.setGroup("speakly-stars", value: ["1-1"])
    try prior.setGroup("speakly-rate", value: 0.5)
    let original = try await store.commit(prior, replacing: nil)

    let url = try sampleImport(directory)
    let preview = try await ReviewFileTransfer.prepareImport(url: url, kind: .study, store: store)
    #expect(preview.skippedInterviewProfile)
    #expect(!preview.availableGroups.contains(WebStudyBackup.interviewProfileGroup))
    #expect(preview.availableGroups.contains("speakly-stars"))
    #expect(try await store.read().revision == original.revision)
    // An empty selection or a group not in this file cannot mutate the store.
    await #expect(throws: ReviewDataError.emptyBackup) {
        _ = try await store.commitTransfer(preview, selecting: [])
    }
    await #expect(throws: ReviewDataError.emptyBackup) {
        _ = try await store.commitTransfer(preview, selecting: [WebStudyBackup.interviewProfileGroup])
    }
    #expect(try await store.read().revision == original.revision)
    let restored = try await store.commitTransfer(preview, selecting: ["speakly-stars"])
    let expected = try WebStudyBackup.read(Data(contentsOf: url))
    let expectedStars = try expected.group("speakly-stars", as: [String].self)
    #expect(try restored.study.group("speakly-stars", as: [String].self) == expectedStars)
    #expect(try restored.study.group("speakly-rate", as: Double.self) == 0.5)
    #expect(restored.study.includedGroups == prior.includedGroups)
}

@Test func filesExportRequiresExplicitProfileConsentEvenAfterOptedInImport() async throws {
    let directory = try transferScratch()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ReviewSnapshotStore(directory: directory)
    let profile = WebStudyBackup.interviewProfileGroup
    let url = try sampleImport(directory)
    let incoming = try await ReviewFileTransfer.prepareImport(url: url, kind: .study,
                                                              store: store, includeProfile: true)
    #expect(incoming.availableGroups.contains(profile))
    let restored = try await store.commitTransfer(incoming, selecting: Set(incoming.availableGroups))
    let outgoing = try await ReviewFileTransfer.prepareExport(kind: .study, store: store)
    let requested: Set<String> = ["speakly-stars", profile]
    let filtered = try await outgoing.export(selecting: requested)
    #expect(try WebStudyBackup.read(filtered, includeProfile: true).includedGroups == ["speakly-stars"])
    let explicitlyIncluded = try await outgoing.export(selecting: requested, includeProfile: true)
    #expect(try WebStudyBackup.read(explicitlyIncluded, includeProfile: true).includedGroups == requested.sorted())
    #expect(try await store.read().revision == restored.revision)
}

@Test func filesFlashcardImportShowsCountsAndMergesWithoutOverwriting() async throws {
    let directory = try transferScratch()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ReviewSnapshotStore(directory: directory)
    var deck = ReviewDeck()
    try deck.upsert(ReviewCard(id: "kept", front: "Good morning", back: "Chào buổi sáng"))
    try deck.grade(id: "kept", .good, nowMS: 1_000)
    var prior = WebStudyBackup()
    try prior.updateDeck(deck)
    try prior.setGroup("speakly-stars", value: ["1-1"])
    let original = try await store.commit(prior, replacing: nil)

    let fixture = try WebStudyBackup.read(Data(contentsOf: sampleImport(directory)))
    let cardFile = directory.appendingPathComponent("cards.json")
    try fixture.deck().cardFile().write(to: cardFile)
    let preview = try await ReviewFileTransfer.prepareImport(url: cardFile, kind: .flashcards,
                                                            store: store, starterIDs: ["starter-0-0"])
    #expect(preview.addedCards == 1 && preview.restoredSchedules == 2)
    #expect(try await store.read().revision == original.revision)
    let applied = try await store.commitTransfer(preview)
    let merged = try applied.study.deck()
    #expect(merged.cards.count == 2)
    #expect(merged.schedule["kept"] == deck.schedule["kept"])
    #expect(try applied.study.group("speakly-stars", as: [String].self) == ["1-1"])

    let repeated = try await ReviewFileTransfer.prepareImport(url: cardFile, kind: .flashcards,
                                                             store: store, starterIDs: ["starter-0-0"])
    #expect(repeated.addedCards == 0 && repeated.restoredSchedules == 0)
    await #expect(throws: ReviewDataError.emptyBackup) { _ = try await store.commitTransfer(repeated) }
    #expect(try await store.read().revision == applied.revision)
}

@Test func filesCancellationAndStaleConfirmationDoNotOverwriteNewerProgress() async throws {
    let directory = try transferScratch()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ReviewSnapshotStore(directory: directory)
    let url = try sampleImport(directory)
    let preview = try await ReviewFileTransfer.prepareImport(url: url, kind: .study, store: store)

    let canceled = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        return try await store.commitTransfer(preview, selecting: ["speakly-stars"])
    }
    await #expect(throws: CancellationError.self) { _ = try await canceled.value }
    #expect(try await store.read().revision == nil)

    var updated = WebStudyBackup()
    try updated.setGroup("speakly-stars", value: ["3-2"])
    let newer = try await store.commit(updated, replacing: nil)
    await #expect(throws: ReviewDataError.staleRevision) {
        _ = try await store.commitTransfer(preview, selecting: ["speakly-stars"])
    }
    let actual = try await store.read()
    #expect(actual.revision == newer.revision)
    #expect(try actual.study.group("speakly-stars", as: [String].self) == ["3-2"])
}

@Test func filesAreBoundedAndDirectoriesOrWrongFormatsLeaveStoreUntouched() async throws {
    let directory = try transferScratch()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ReviewSnapshotStore(directory: directory)
    let file = directory.appendingPathComponent("oversize.json")
    try Data().write(to: file)
    let writer = try FileHandle(forWritingTo: file)
    try writer.truncate(atOffset: UInt64(WebStudyBackup.cardFileMaximumBytes + 1))
    try writer.close()

    await #expect(throws: ReviewDataError.fileTooLarge) {
        _ = try await ReviewFileTransfer.prepareImport(url: file, kind: .flashcards, store: store)
    }
    await #expect(throws: ReviewDataError.self) {
        _ = try await ReviewFileTransfer.prepareImport(url: directory, kind: .study, store: store)
    }
    let mismatchedType = try sampleImport(directory)
    await #expect(throws: ReviewDataError.self) {
        _ = try await ReviewFileTransfer.prepareImport(url: mismatchedType, kind: .flashcards, store: store)
    }
    #expect(try await store.read().revision == nil)
}
