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

    // Carried from PR #20: a preview prepared before the profile was removed must not export it.
    let profiles = InterviewProfiles(store: store)
    _ = try await profiles.replace(nil, expected: restored.revision)
    await #expect(throws: ReviewDataError.staleRevision) {
        _ = try await outgoing.export(selecting: requested, includeProfile: true)
    }
    let refreshed = try await ReviewFileTransfer.prepareExport(kind: .study, store: store)
    #expect(!refreshed.availableGroups.contains(profile))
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


@Test func ambiguousCardsNeverReplaceAReadableSnapshot() async throws {
    let directory = try transferScratch()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ReviewSnapshotStore(directory: directory)
    var prior = WebStudyBackup()
    try prior.setGroup("speakly-stars", value: ["0-3"])
    let first = try await store.commit(prior, replacing: nil)
    for ids in [["clash", "clash"], ["starter-0-0"], ["starter-unknown"]] {
        let cards = ids.map { ["id": $0, "front": "Example", "back": "Ví dụ"] }
        let invalid: [String: Any] = ["cards": cards, "schedule": [String: Any]()]
        let data = try JSONSerialization.data(withJSONObject: [
            "format": "speakly-backup-1", "data": ["speakly-flashcards": invalid]
        ] as [String: Any])
        let file = directory.appendingPathComponent("invalid.json")
        try data.write(to: file)
        await #expect(throws: ReviewDataError.invalidGroup("speakly-flashcards")) {
            _ = try await ReviewFileTransfer.prepareImport(url: file, kind: .study, store: store)
        }
        let after = try await store.read()
        #expect(after.revision == first.revision)
        #expect(try after.study.group("speakly-stars", as: [String].self) == ["0-3"])
    }
}

/// Web -> Files preview -> actual LearningFileStore -> restart -> Files export.
/// Supply supported dictation content; private/media IDs still use native safety rules.
@Test func elevenGroupTransferRestoresLiveLearningBeforeAndAfterRestart() async throws {
    let directory = try transferScratch()
    defer { try? FileManager.default.removeItem(at: directory) }
    let database = ReviewSnapshotStore(directory: directory)
    let ios = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { root, _ in root.deletingLastPathComponent() }
    let content = ios.appendingPathComponent("Generated/Learning")
    let learning = LearningFileStore(content: content, directory: directory, transferStore: database)
    let catalog = try await learning.catalog()
    let routine = try #require(catalog.decks.first { $0.id == "routine:work0#1" })
    let done = try #require(catalog.decks.first { $0.id == "lesson:work0" })
    let other = try #require(catalog.decks.first { $0.id == "lesson:work1" })
    let before = try await learning.progress()
    let fixture = try sampleImport(directory)
    var wire = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: fixture)) as? [String: Any])
    var groups = try #require(wire["data"] as? [String: Any])
    groups[LearningBackup.routine] = [
        "active": ["id": "work0#1", "step": 1, "hints": 2, "heard": true] as [String: Any],
        "paused": [["id": "remote-only", "step": 0] as [String: Any]],
        "reviews": ["work0#1": "2026-12-17"], "intervals": ["work0#1": 4]
    ] as [String: Any]
    groups[LearningBackup.drills] = ["work0", "remote-only"]
    groups[LearningBackup.filters] = ["category": "Công việc", "type": "text", "unfinished": true] as [String: Any]
    groups[MediaDictationHistory.mistakesGroup] = [] as [[String: Any]]
    wire["data"] = groups
    try JSONSerialization.data(withJSONObject: wire).write(to: fixture)
    let incoming = try await ReviewFileTransfer.prepareImport(url: fixture, kind: .study, store: database,
                                                              includeProfile: true)
    #expect(Set(incoming.availableGroups) == WebStudyBackup.groupNames)
    #expect(try await learning.progress() == before)
    _ = try await database.commitTransfer(incoming, selecting: WebStudyBackup.groupNames)
    await #expect(throws: ReviewDataError.staleRevision) { try await learning.save(before) }

    let restart = LearningFileStore(content: content, directory: directory, transferStore: database)
    var native = try await restart.progress()
    #expect(native.lastDeck == routine.id && native.activeRoutine == routine.id)
    #expect(native.index(routine) == 1 && native.hints[routine.id] == 2)
    #expect(native.reviewDates[routine.id] == "2026-12-17")
    #expect(native.intervals[routine.id] == 4)
    #expect(native.completed.contains(done.id))
    let prefs = try #require(native.speakingFilters)
    let options = catalog.speakingLessons(prefs, completed: native.completed)
    #expect(!options.contains { $0.id == done.id } && options.contains { $0.id == other.id })
    native.finish(other)
    native.select(2, in: routine)
    try await restart.save(native)
    let exporter = try await ReviewFileTransfer.prepareExport(kind: .study, store: database)
    #expect(Set(exporter.availableGroups) == WebStudyBackup.groupNames)
    let exported = try await exporter.export(selecting: WebStudyBackup.groupNames, includeProfile: true)
    let object = try #require(JSONSerialization.jsonObject(with: exported) as? [String: Any])
    let values = try #require(object["data"] as? [String: Any])
    let schedule = try #require(values[LearningBackup.routine] as? [String: Any])
    let active = try #require(schedule["active"] as? [String: Any])
    #expect(active["step"] as? Int == 2 && active["heard"] as? Bool == true)
    #expect((schedule["paused"] as? [[String: Any]])?.first?["id"] as? String == "remote-only")
    let ids = try #require(values[LearningBackup.drills] as? [String])
    #expect(Set(ids) == ["work0", "work1", "remote-only"])
    let returned = try WebStudyBackup.read(exported, includeProfile: true)
    #expect(try returned.group(LearningBackup.filters, as: SpeakingLibraryFilters.self) == prefs)
    #expect(!String(decoding: exported, as: UTF8.self).contains(routine.cards[0].text))
}

@Test func nativeLearningMigratesOnlyUnrepresentedGroupsAndRejectsInvalidRestore() async throws {
    let directory = try transferScratch()
    defer { try? FileManager.default.removeItem(at: directory) }
    let ios = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { root, _ in root.deletingLastPathComponent() }
    let content = ios.appendingPathComponent("Generated/Learning")
    let legacy = LearningFileStore(content: content, directory: directory)
    let library = try await legacy.catalog()
    let known = try #require(library.decks.first { $0.id == "lesson:work0" })
    var original = LearningProgress()
    original.finish(known)
    try await legacy.save(original)
    let database = ReviewSnapshotStore(directory: directory)
    var backup = WebStudyBackup()
    try backup.setGroup(LearningBackup.filters, value: ["query": "forecast"])
    let first = try await database.commit(backup, replacing: nil)
    let upgraded = LearningFileStore(content: content, directory: directory, transferStore: database)
    let live = try await upgraded.progress()
    #expect(live.completed.contains(known.id))
    #expect(live.speakingFilters?.query == "forecast")
    let migrated = try await database.read()
    #expect(migrated.revision != first.revision)
    #expect(try migrated.study.group(LearningBackup.drills, as: [String].self) == ["work0"])
    let bad = directory.appendingPathComponent("bad.json")
    try Data(#"{"format":"speakly-backup-1","data":{"speakly-five-minute":{"active":{"id":"work0#1","step":77},"reviews":{}}}}"#.utf8).write(to: bad)
    await #expect(throws: ReviewDataError.invalidGroup(LearningBackup.routine)) {
        _ = try await ReviewFileTransfer.prepareImport(url: bad, kind: .study, store: database)
    }
    #expect(try await database.read().revision == migrated.revision)
    #expect(try await upgraded.progress() == live)
}

@Test func unreadableCurrentGenerationIsNotTreatedAsCorruption() async throws {
    let directory = try transferScratch()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ReviewSnapshotStore(directory: directory)
    var first = WebStudyBackup()
    try first.setGroup("speakly-stars", value: ["0-1"])
    let older = try await store.commit(first, replacing: nil)
    var second = first
    try second.setGroup("speakly-stars", value: ["0-2"])
    let newest = try await store.commit(second, replacing: older.revision)
    let current = directory.appendingPathComponent("SpeaklyReview-v1")
        .appendingPathComponent(try #require(newest.revision).uuidString + ".json")
    let manager = FileManager.default
    try manager.setAttributes([.posixPermissions: 0], ofItemAtPath: current.path)
    defer { try? manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: current.path) }
    // A privileged runner can still read the file; the permission case cannot be simulated there.
    guard !manager.isReadableFile(atPath: current.path) else { return }
    await #expect(throws: CocoaError.self) { _ = try await store.read() }
    await #expect(throws: CocoaError.self) { _ = try await store.commit(first, replacing: newest.revision) }
    try manager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: current.path)
    let restored = try await store.read()
    #expect(restored.revision == newest.revision && !restored.recoveredPrevious)
    #expect(try restored.study.group("speakly-stars", as: [String].self) == ["0-2"])
}

@Test func recoveredReviewRejectsRoutineWritesAndAllowsConfirmedStudyRestore() async throws {
    let directory = try transferScratch()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ReviewSnapshotStore(directory: directory)
    let url = try sampleImport(directory)

    var prior = WebStudyBackup()
    try prior.setGroup("speakly-stars", value: ["0-1"])
    try prior.setGroup("speakly-rate", value: 0.75)
    var profile = InterviewProfile()
    profile.remember = true
    profile.currentJob = "Synthetic original profile"
    try prior.setGroup(WebStudyBackup.interviewProfileGroup, value: profile, includeProfile: true)
    let first = try await store.commit(prior, replacing: nil)

    let healthyPreview = try await ReviewFileTransfer.prepareImport(url: url, kind: .study, store: store)
    #expect(!healthyPreview.recoveredPrevious)
    let ios = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { root, _ in root.deletingLastPathComponent() }
    let workspace = LocalReviewWorkspace(catalogURL: ios.appendingPathComponent("Generated/Review/index.json"), store: store)
    let openPage = try await workspace.open()
    #expect(openPage.stars == ["0-1"] && !openPage.recovered)

    var next = prior
    try next.setGroup("speakly-stars", value: ["0-2"])
    let newest = try await store.commit(next, replacing: first.revision)
    let folder = directory.appendingPathComponent("SpeaklyReview-v1")
    let manifest = folder.appendingPathComponent("index.json")
    let current = folder.appendingPathComponent(try #require(newest.revision).uuidString + ".json")
    let unreadable = Data("synthetic unreadable generation".utf8)
    try unreadable.write(to: current, options: .atomic)
    let manifestBefore = try Data(contentsOf: manifest)
    let filesBefore = try Set(FileManager.default.contentsOfDirectory(atPath: folder.path))

    let recovered = try await workspace.open()
    #expect(recovered.revision == openPage.revision && recovered.recovered && recovered.stars == ["0-1"])
    await #expect(throws: ReviewDataError.recoveryRequired) {
        _ = try await workspace.save(.toggle("0-1"), revision: openPage.revision)
    }
    await #expect(throws: ReviewDataError.recoveryRequired) {
        _ = try await workspace.save(.practice("0-1", "2026-12-19"), revision: recovered.revision)
    }
    await #expect(throws: ReviewDataError.recoveryRequired) {
        _ = try await InterviewProfiles(store: store).replace(nil, expected: recovered.revision)
    }

    var deck = ReviewDeck()
    try deck.upsert(ReviewCard(id: "new-test-card", front: "Take the train.", back: "Đi tàu."))
    let cards = directory.appendingPathComponent("merge.json")
    try deck.cardFile().write(to: cards)
    let merge = try await ReviewFileTransfer.prepareImport(url: cards, kind: .flashcards, store: store)
    #expect(merge.recoveredPrevious && merge.addedCards == 1)
    await #expect(throws: ReviewDataError.recoveryRequired) { _ = try await store.commitTransfer(merge) }

    // The revision is the same as the old healthy preview, but the recovery
    // state changed. Confirming that old preview must not silently repair it.
    await #expect(throws: ReviewDataError.staleRevision) {
        _ = try await store.commitTransfer(healthyPreview, selecting: ["speakly-stars"])
    }
    let exported = try await ReviewFileTransfer.prepareExport(kind: .study, store: store)
    #expect(exported.recoveredPrevious)
    let exportedBytes = try await exported.export(selecting: ["speakly-stars"])
    let exportedStudy = try WebStudyBackup.read(exportedBytes)
    #expect(try exportedStudy.group("speakly-stars", as: [String].self) == ["0-1"])
    #expect(try Data(contentsOf: manifest) == manifestBefore)
    #expect(try Data(contentsOf: current) == unreadable)
    #expect(try Set(FileManager.default.contentsOfDirectory(atPath: folder.path)) == filesBefore)

    let confirmed = try await ReviewFileTransfer.prepareImport(url: url, kind: .study, store: store)
    #expect(confirmed.recoveredPrevious)
    let repaired = try await store.commitTransfer(confirmed, selecting: ["speakly-stars"])
    #expect(!repaired.recoveredPrevious && repaired.revision != recovered.revision)
    #expect(try repaired.study.group("speakly-rate", as: Double.self) == 0.75)
    #expect(try repaired.study.group(WebStudyBackup.interviewProfileGroup, as: InterviewProfile.self) == profile)
    let after = try await workspace.save(.toggle("0-1"), revision: repaired.revision)
    #expect(!after.recovered && after.revision != repaired.revision)
}

@Test func staleReviewExportRejectsChangedAndDeletedProfileAtBothBoundaries() async throws {
    let directory = try transferScratch()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ReviewSnapshotStore(directory: directory)
    let profiles = InterviewProfiles(store: store)
    let profileGroup = WebStudyBackup.interviewProfileGroup
    let groups: Set<String> = ["speakly-stars", profileGroup]

    var profile = InterviewProfile()
    profile.currentJob = "Synthetic profile one"
    profile.remember = true
    var study = WebStudyBackup()
    try study.setGroup("speakly-stars", value: ["0-1"])
    try study.setGroup(profileGroup, value: profile, includeProfile: true)
    let original = try await store.commit(study, replacing: nil)
    let oldPreview = try await ReviewFileTransfer.prepareExport(kind: .study, store: store)
    let oldHandoff = try await oldPreview.prepareTransfer(selecting: groups, includeProfile: true)
    let oldBytes = try await oldHandoff.bytesForTransfer()
    #expect(try WebStudyBackup.read(oldBytes, includeProfile: true).group(profileGroup, as: InterviewProfile.self) == profile)

    profile.currentJob = "Synthetic profile two"
    let changed = try await profiles.replace(profile, expected: original.revision)
    await #expect(throws: ReviewDataError.staleRevision) {
        _ = try await oldPreview.export(selecting: groups, includeProfile: true)
    }
    await #expect(throws: ReviewDataError.staleRevision) { _ = try await oldHandoff.bytesForTransfer() }

    let freshPreview = try await ReviewFileTransfer.prepareExport(kind: .study, store: store)
    let defaultBytes = try await freshPreview.export(selecting: groups)
    #expect(try WebStudyBackup.read(defaultBytes, includeProfile: true).includedGroups == ["speakly-stars"])
    let freshHandoff = try await freshPreview.prepareTransfer(selecting: groups, includeProfile: true)
    let freshBytes = try await freshHandoff.bytesForTransfer()
    #expect(try WebStudyBackup.read(freshBytes, includeProfile: true).group(profileGroup, as: InterviewProfile.self) == profile)

    _ = try await profiles.replace(nil, expected: changed.revision)
    await #expect(throws: ReviewDataError.staleRevision) {
        _ = try await freshPreview.export(selecting: groups, includeProfile: true)
    }
    await #expect(throws: ReviewDataError.staleRevision) { _ = try await freshHandoff.bytesForTransfer() }
    let afterDeletion = try await ReviewFileTransfer.prepareExport(kind: .study, store: store)
    #expect(afterDeletion.availableGroups == ["speakly-stars"])
}

@Test func staleReviewExportRejectsRecoveryTransitionsAndChangedActiveGeneration() async throws {
    let directory = try transferScratch()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ReviewSnapshotStore(directory: directory)
    let groups: Set<String> = ["speakly-stars"]
    let folder = directory.appendingPathComponent("SpeaklyReview-v1")
    let manifest = folder.appendingPathComponent("index.json")
    let unreadable = Data("{}".utf8)

    var base = WebStudyBackup()
    try base.setGroup("speakly-stars", value: ["0-1"])
    let first = try await store.commit(base, replacing: nil)
    let healthyPreview = try await ReviewFileTransfer.prepareExport(kind: .study, store: store)
    let healthyHandoff = try await healthyPreview.prepareTransfer(selecting: groups)

    var second = base
    try second.setGroup("speakly-stars", value: ["0-2"])
    let next = try await store.commit(second, replacing: first.revision)
    let nextFile = folder.appendingPathComponent(try #require(next.revision).uuidString + ".json")
    try unreadable.write(to: nextFile, options: .atomic)
    let recovered = try await store.read()
    #expect(recovered.recoveredPrevious && recovered.revision == first.revision)
    await #expect(throws: ReviewDataError.staleRevision) { _ = try await healthyPreview.export(selecting: groups) }
    await #expect(throws: ReviewDataError.staleRevision) { _ = try await healthyHandoff.bytesForTransfer() }

    let firstFallback = try await ReviewFileTransfer.prepareExport(kind: .study, store: store)
    let firstFallbackHandoff = try await firstFallback.prepareTransfer(selecting: groups)
    let fallbackBytes = try await firstFallbackHandoff.bytesForTransfer()
    #expect(firstFallback.recoveredPrevious)
    #expect(try WebStudyBackup.read(fallbackBytes).group("speakly-stars", as: [String].self) == ["0-1"])

    let importURL = try sampleImport(directory)
    let restoration = try await ReviewFileTransfer.prepareImport(url: importURL, kind: .study, store: store)
    let replaced = try await store.commitTransfer(restoration, selecting: groups)
    let replacedFile = folder.appendingPathComponent(try #require(replaced.revision).uuidString + ".json")
    try unreadable.write(to: replacedFile, options: .atomic)
    let recoveredAgain = try await store.read()
    #expect(recoveredAgain.recoveredPrevious && recoveredAgain.revision == recovered.revision)
    #expect(recoveredAgain.study == recovered.study)
    await #expect(throws: ReviewDataError.staleRevision) { _ = try await firstFallback.export(selecting: groups) }
    await #expect(throws: ReviewDataError.staleRevision) { _ = try await firstFallbackHandoff.bytesForTransfer() }

    let secondFallback = try await ReviewFileTransfer.prepareExport(kind: .study, store: store)
    let confirmed = try await secondFallback.prepareTransfer(selecting: groups)
    let currentBytes = try await confirmed.bytesForTransfer()
    #expect(try WebStudyBackup.read(currentBytes).group("speakly-stars", as: [String].self) == ["0-1"])
    let fallbackFile = folder.appendingPathComponent(try #require(first.revision).uuidString + ".json")
    try unreadable.write(to: fallbackFile, options: .atomic)
    let manifestBytes = try Data(contentsOf: manifest)
    await #expect(throws: ReviewDataError.staleRevision) { _ = try await confirmed.bytesForTransfer() }
    await #expect(throws: ReviewDataError.invalidDocument) {
        _ = try await ReviewFileTransfer.prepareImport(url: importURL, kind: .study, store: store)
    }
    #expect(try Data(contentsOf: manifest) == manifestBytes)
    #expect(try Data(contentsOf: replacedFile) == unreadable)
    #expect(try Data(contentsOf: fallbackFile) == unreadable)
}

@Test func staleReviewExportRejectsChangedContentsUnderTheSameRevision() async throws {
    let directory = try transferScratch()
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ReviewSnapshotStore(directory: directory)
    let groups: Set<String> = ["speakly-stars"]
    var study = WebStudyBackup()
    try study.setGroup("speakly-stars", value: ["0-1"])
    let snapshot = try await store.commit(study, replacing: nil)
    let preview = try await ReviewFileTransfer.prepareExport(kind: .study, store: store)
    let handoff = try await preview.prepareTransfer(selecting: groups)

    // Synthetic local-file replacement with a still-decodable snapshot.
    let current = directory.appendingPathComponent("SpeaklyReview-v1")
        .appendingPathComponent(try #require(snapshot.revision).uuidString + ".json")
    try study.setGroup("speakly-stars", value: ["0-2"])
    try study.export().write(to: current, options: .atomic)
    let changed = try await store.read()
    #expect(changed.revision == snapshot.revision && !changed.recoveredPrevious)
    await #expect(throws: ReviewDataError.staleRevision) { _ = try await preview.export(selecting: groups) }
    await #expect(throws: ReviewDataError.staleRevision) { _ = try await handoff.bytesForTransfer() }

    let fresh = try await ReviewFileTransfer.prepareExport(kind: .study, store: store)
    let bytes = try await fresh.export(selecting: groups)
    #expect(try WebStudyBackup.read(bytes).group("speakly-stars", as: [String].self) == ["0-2"])
}
