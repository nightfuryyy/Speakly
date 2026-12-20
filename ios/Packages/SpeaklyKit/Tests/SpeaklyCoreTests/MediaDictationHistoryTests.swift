import Foundation
import SpeaklyCore
import SpeaklyServices
import Testing

private struct DictationWireAttempt: Codable, Equatable {
    let score: Int
    let dialogue: Bool
}

private struct DictationWireRetry: Codable, Equatable {
    let key: String
    let wordIndexes: [Int]
}

private func mediaForHistory() throws -> MediaLibrary {
    let ios = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { file, _ in file.deletingLastPathComponent() }
    let bytes = try Data(contentsOf: ios.appendingPathComponent("Generated/Media/library.json"))
    return try MediaLibrary.decode(bytes)
}

@Test func dictationUsesReferenceIndicesAndExtraOnlyMistakesStayQueued() throws {
    let library = try mediaForHistory()
    let result = try MediaDictation.check(["We can meet tomorrow."], answer: "Um we cannot meet")
    let item = try #require(library.dialogues.first)
    var journal = MediaDictationHistory()
    try journal.record(.init(id: item.id, result: result), in: library)
    #expect(journal.retries.first?.wordIndexes == [1, 3])
    let hint = MediaDictation.hint(["We can meet tomorrow."], focusing: [1, 3])
    #expect(hint == ["We ____ ____ ____"])

    let extra = try MediaDictation.check(["We can meet."], answer: "We can meet now.")
    try journal.record(.init(id: item.id, result: extra), in: library)
    #expect(journal.retries.count == 1)
    #expect(journal.retries.first?.wordIndexes == [])
    let perfect = try MediaDictation.check(item.lines, answer: item.lines.joined(separator: " "))
    try journal.record(.init(id: item.id, result: perfect), in: library)
    #expect(journal.retries.isEmpty)
    #expect(journal.attempts.first?.score == 100)
}

@Test func dictationReviewUsesEditKindsNotRoundedScore() throws {
    let library = try mediaForHistory()
    let item = try #require(library.dialogues.first)
    let expected = Array(repeating: "right", count: 200)
    let result = try MediaDictation.check([expected.joined(separator: " ")],
                                          answer: (["wrong"] + expected.dropFirst()).joined(separator: " "))
    #expect(result.score == 100)
    #expect(!result.corrections.isEmpty)
    var journal = MediaDictationHistory()
    try journal.record(.init(id: item.id, result: result), in: library)
    #expect(journal.retries.first?.wordIndexes == [0])
}

@Test func dictationStoreKeepsLatestCountsTracksAttemptKindAndNeverPersistsLearnerText() async throws {
    let library = try mediaForHistory()
    let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: scratch) }
    let store = ReviewSnapshotStore(directory: scratch)
    var base = WebStudyBackup()
    try base.setGroup("speakly-stars", value: ["0-1"])
    let initial = try await store.commit(base, replacing: nil)
    let marker = "SyntheticCorrectnessMarker"
    for item in library.dialogues {
        let answer = try MediaDictation.check(item.lines, answer: marker)
        _ = try await store.recordDictation(.init(id: item.id, result: answer), library: library)
    }

    let cue = try #require(library.films.first?.cues.first)
    let answer = try MediaDictation.check([cue.text], answer: marker)
    _ = try await store.recordDictation(.init(id: cue.id, result: answer), library: library)
    let reopened = ReviewSnapshotStore(directory: scratch)
    let restored = try await reopened.dictationHistory(library: library)
    let snapshot = try await reopened.read()
    #expect(snapshot.revision != initial.revision)
    #expect(try snapshot.study.group("speakly-stars", as: [String].self) == ["0-1"])
    #expect(restored.attempts.count == 20)
    #expect(restored.attempts.first?.dialogue == false)
    let restWereDialogues = restored.attempts.dropFirst().allSatisfy { $0.dialogue }
    #expect(restWereDialogues)
    #expect(restored.retries.count == 12)
    #expect(restored.retries.first?.id == cue.id)
    let retainedIDs = restored.retries.dropFirst().map(\.id)
    let expectedIDs = library.dialogues.suffix(11).reversed().map(\.id)
    #expect(retainedIDs == expectedIDs)
    let bytes = try snapshot.study.export()
    let document = String(decoding: bytes, as: UTF8.self)
    #expect(!document.contains(marker))
    #expect(!document.contains(cue.text))
    let retryGroup = try snapshot.study.group(MediaDictationHistory.mistakesGroup, as: [DictationWireRetry].self)
    #expect(retryGroup?.first?.key == #"[null,false,"/audio/films/0-0.mp3"]"#)

    for nonAnswer in ["", "…?!", "🙂", " — "] {
        let comparison = try MediaDictation.check([cue.text], answer: nonAnswer)
        await #expect(throws: PracticeError.content) {
            _ = try await reopened.recordDictation(.init(id: cue.id, result: comparison), library: library)
        }
    }
    #expect(try await reopened.read().revision == snapshot.revision)
    #expect(try await reopened.dictationHistory(library: library) == restored)
}

@Test func dictationTransfersSanitizeUnsafeIDsAndPreserveUnrelatedGroups() async throws {
    let library = try mediaForHistory()
    let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: scratch) }
    let store = ReviewSnapshotStore(directory: scratch)
    var backup = WebStudyBackup()
    try backup.setGroup("speakly-rate", value: 1.25)
    _ = try await store.commit(backup, replacing: nil)
    var incoming = WebStudyBackup()
    let publicKey = #"[null,true,"/audio/dictation/0.mp3"]"#
    let arbitraryKey = #"[null,true,"/audio/dictation/PrivateMarker.mp3"]"#
    let localKey = #"["synthetic-private-key",true,0]"#
    try incoming.setGroup(MediaDictationHistory.mistakesGroup, value: [
        DictationWireRetry(key: arbitraryKey, wordIndexes: [0]),
        DictationWireRetry(key: localKey, wordIndexes: [1]),
        DictationWireRetry(key: publicKey, wordIndexes: [0, 257, 1200, 0]),
        DictationWireRetry(key: publicKey, wordIndexes: [2])
    ])
    try incoming.setGroup(MediaDictationHistory.scoresGroup, value: (0..<23).map {
        DictationWireAttempt(score: $0, dialogue: true)
    })
    let url = scratch.appendingPathComponent("synthetic-web-backup.json")
    try incoming.export().write(to: url, options: .atomic)
    let preview = try await ReviewFileTransfer.prepareImport(url: url, kind: .study, store: store)
    let initial = try await store.read()
    #expect(!initial.study.includedGroups.contains(MediaDictationHistory.scoresGroup))
    #expect(preview.availableGroups == [MediaDictationHistory.scoresGroup, MediaDictationHistory.mistakesGroup])
    let outcome = try await store.commitTransfer(preview, selecting: Set(preview.availableGroups))
    #expect(try outcome.study.group("speakly-rate", as: Double.self) == 1.25)
    let imported = try outcome.study.group(MediaDictationHistory.mistakesGroup, as: [DictationWireRetry].self)
    let records = try #require(imported)
    #expect(records == [.init(key: publicKey, wordIndexes: [0])])
    let restored = try await store.dictationHistory(library: library)
    #expect(restored.attempts.map(\.score) == Array(0..<20))
    #expect(restored.retries.first?.id == "dictation:0")
    let export = try await ReviewFileTransfer.prepareExport(kind: .study, store: store)
    let file = try await export.export(selecting: Set(preview.availableGroups))
    #expect(!String(decoding: file, as: UTF8.self).contains("PrivateMarker"))
    #expect(!String(decoding: file, as: UTF8.self).contains("synthetic-private-key"))
    let exported = try WebStudyBackup.read(file)
    let wireRetries = try exported.group(MediaDictationHistory.mistakesGroup, as: [DictationWireRetry].self)
    #expect(wireRetries == records)
}

@Test func dictationOnlyUnsupportedMistakesCannotClearQueueAndAllPublicExercisesMatch() throws {
    let library = try mediaForHistory()
    let cueIDs = library.films.flatMap(\.cues).map(\.id)
    for id in library.dialogues.map(\.id) + cueIDs {
        var history = MediaDictationHistory()
        let result = try MediaDictation.check(["Hello."], answer: "Goodbye.")
        try history.record(.init(id: id, result: result), in: library)
        let encoded = try history.applying(to: WebStudyBackup())
        let restored = try MediaDictationHistory(encoded, library: library)
        #expect(restored.retries.first?.id == id)
    }
    var privateOnly = WebStudyBackup()
    try privateOnly.setGroup(MediaDictationHistory.mistakesGroup,
                             value: [DictationWireRetry(key: "not-a-public-key", wordIndexes: [0])])
    #expect(try MediaDictationHistory.transferProjection(privateOnly).includedGroups.isEmpty)
    try privateOnly.setGroup(MediaDictationHistory.mistakesGroup, value: [DictationWireRetry]())
    let emptyProjection = try MediaDictationHistory.transferProjection(privateOnly)
    #expect(emptyProjection.includedGroups == [MediaDictationHistory.mistakesGroup])
}

@Test func filmPhraseSelectionPreservesWebSuggestionsAndRepeatedWords() throws {
    let cues = try mediaForHistory().films.flatMap(\.cues)
    for cue in cues {
        let phrase = MediaPhrase(cue.text, suggestion: cue.phrase)
        let suggestion = try #require(phrase.text(in: phrase.suggestion))
        if cue.id == "films:0-0" { #expect(suggestion == "would you mind") }
    }
    let local = MediaPhrase("I know I can't go", suggestion: [4, 1])
    #expect(local.suggestion == nil)
    #expect(local.text(in: 2...3) == "I can't")
    #expect(local.text(in: 2...2) == "I")
    #expect(local.text(in: 0...9) == nil)
}
