import Foundation
import SpeaklyCore
import Testing

private let shelfFixture = """
WEBVTT

00:00.200 --> 00:01.700
Choose the familiar notebook.

00:02.000 --> 00:03.500
Take the notebook upstairs.
"""

@Test func savedMediaSearchOpensTheRightSourceAndLineAfterRestart() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let track = try LocalTrack(id: UUID(), subtitles: Data(shelfFixture.utf8), duration: 9, join: false)
    let identical = try LocalTrack(id: UUID(), subtitles: Data(shelfFixture.utf8), duration: 9, join: false)
    let a = String(repeating: "a", count: 64)
    let b = String(repeating: "b", count: 64)
    func record(title: String, digest: String) throws -> MediaShelfSource {
        try MediaShelfSource(id: UUID(), title: title, media: Data([1]), subtitles: Data([2]),
            mediaDigest: digest, cues: track.cues, selection: 1, offset: 4)
    }
    let first = try record(title: "First rehearsal", digest: a)
    let other = try record(title: "Other rehearsal", digest: b)
    let store = MediaShelf(directory: directory)
    let before = try await store.all()
    #expect(before.isEmpty, "Opening/parsing inputs alone must not save them.")
    try await store.save(first)
    try await store.save(other)
    let reopened = MediaShelf(directory: directory)
    let hits = try await reopened.search("UPSTAIRS")
    #expect(Set(hits.map(\.id.sourceID)) == Set([first.id, other.id]))
    #expect(hits.allSatisfy { $0.id.line == 1 && !$0.id.youtube })
    let fromTitle = try await reopened.search("First rehearsal")
    #expect(fromTitle.map(\.id.sourceID) == [first.id])
    let target = try #require(fromTitle.first?.id)
    let original = try await reopened.resolve(target)
    #expect(original.offset == 4)
    #expect(original.restoredLine(target.line, in: identical, mediaDigest: b) == nil)
    #expect(original.restoredLine(target.line, in: identical, mediaDigest: a) == 1)
    let changed = try LocalTrack(id: UUID(), subtitles: Data(shelfFixture.replacingOccurrences(of: "upstairs", with: "home").utf8),
                                 duration: 9, join: false)
    #expect(original.restoredLine(target.line, in: changed, mediaDigest: a) == nil)
    let early = "WEBVTT\n\n00:00 --> 00:00.150\nTake this.\n\n"
    let shifted = try LocalTrack(id: UUID(), subtitles: Data((early + shelfFixture.replacingOccurrences(of: "WEBVTT\n\n", with: "")).utf8),
                                 duration: 9, join: false)
    #expect(original.restoredLine(1, in: shifted, mediaDigest: a) == 2)
    #expect(original.savedIndex(for: 2, in: shifted) == 1)
    #expect(original.savedIndex(for: 0, in: shifted) == nil)
    // Submit through the same durable operation as LocalMediaScreen. Shifting a file cue must never
    // grade the adjacent saved cue or a second source with the same text.
    for line in [0, 1] {
        try await reopened.recordLocal(sourceID: first.id, digest: a, cue: track.cues[line], preferredIndex: line,
                                       exact: false, offset: 4)
    }
    try await reopened.recordLocal(sourceID: other.id, digest: b, cue: track.cues[1], preferredIndex: 1,
                                   exact: false, offset: -1)
    await #expect(throws: LocalTrackError.invalidFile) {
        try await reopened.recordLocal(sourceID: first.id, digest: b, cue: shifted.cues[2], preferredIndex: 2,
                                       exact: true, offset: 4)
    }
    try await reopened.recordLocal(sourceID: first.id, digest: a, cue: shifted.cues[2], preferredIndex: 2,
                                   exact: true, offset: 4)
    let stillDue = try await store.due()
    #expect(stillDue.filter { $0.id.sourceID == first.id }.map(\.id.line) == [0])
    #expect(stillDue.filter { $0.id.sourceID == other.id }.map(\.id.line) == [1])
    let oldCard = MediaCardOrigin.saved(.init(sourceID: first.id, line: 1, youtube: false, cardOffset: -3))
    #expect(first.reusableID(for: identical, digest: a) == first.id)
    #expect(first.reusableID(for: shifted, digest: a) == nil)
    // Even callers bypassing the UI must not reassign an existing UUID to shifted cues.
    let badRewrite = try MediaShelfSource(id: first.id, title: first.title, media: Data([1]), subtitles: Data([2]),
        mediaDigest: a, cues: shifted.cues, selection: 2, offset: 6)
    await #expect(throws: LocalTrackError.invalidFile) { try await reopened.save(badRewrite) }
    let revision = try MediaShelfSource(id: first.reusableID(for: shifted, digest: a) ?? UUID(),
        title: "New subtitle revision", media: Data([1]), subtitles: Data([2]), mediaDigest: a,
        cues: shifted.cues, selection: 2, offset: 6)
    try await reopened.save(revision)
    guard case .saved(let pinned)? = MediaCardOrigin(oldCard.encoded) else {
        Issue.record("Expected the saved media flashcard origin"); return
    }
    let cardSource = try await reopened.resolve(pinned)
    #expect(cardSource.id == first.id && cardSource.lines[pinned.line].text == "Take the notebook upstairs.")
    #expect(pinned.cardOffset == -3)
    let newCard = MediaShelfPosition(sourceID: revision.id, line: 2, youtube: false, cardOffset: 6)
    let newSource = try await reopened.resolve(newCard)
    #expect(newSource.id != cardSource.id && newSource.lines[newCard.line].text == cardSource.lines[pinned.line].text)
    let afterSave = try await reopened.due()
    #expect(afterSave.contains { $0.id.sourceID == first.id && $0.id.line == 0 })
    try await reopened.remove(revision.id)
    try await reopened.remove(first.id)
    let remaining = try await store.search("notebook")
    #expect(remaining.map(\.id.sourceID) == [other.id, other.id])
    await #expect(throws: LocalTrackError.invalidFile) { _ = try await store.resolve(target) }
}

@Test func savedVideoRestoresOnlySanctionedVideoIdentityAndExactCues() async throws {
    let cues = try YouTubeCaptions(data: Data(shelfFixture.utf8))
    let id = UUID()
    let source = try MediaShelfSource(id: id, title: "Practice", videoID: "QATest01234",
                                     cues: cues.cues, selection: 1, offset: -1)
    let restored = try YouTubeCaptions(saved: source)
    #expect(restored.cues == cues.cues && restored.scenes == cues.scenes)
    #expect(source.matches("notebook") == [0, 1] && source.matches("Practice") == [1])
    let second = try MediaShelfSource(id: UUID(), title: "Second video", videoID: "QATest05678",
        cues: cues.cues, selection: 0, offset: 0)
    for source in [source, second] {
        let position = try #require(source.positions("upstairs").first)
        let entry = try YouTubeCaptions.RestoredPassage(source: source, position: position)
        #expect(entry.clip.id == source.videoID && entry.sourceID == source.id)
        #expect(entry.location == .line(1) && entry.captions.cues[1].text == "Take the notebook upstairs.")
        #expect(!entry.opensDictation)
        let other = source.id == second.id ? id : second.id
        #expect(throws: LocalTrackError.invalidFile) {
            try YouTubeCaptions.RestoredPassage(source: source, position: .init(sourceID: other, line: 1, youtube: true))
        }
    }
    #expect(throws: LocalTrackError.invalidFile) {
        try MediaShelfSource(id: id, title: "Practice", videoID: "https://invalid.example/", cues: cues.cues, selection: 0, offset: 0)
    }
    #expect(throws: LocalTrackError.invalidFile) {
        try MediaShelfSource(id: id, title: "Practice", videoID: "QATest01234", media: Data([1]), cues: cues.cues, selection: 0, offset: 0)
    }
    #expect(throws: LocalTrackError.invalidFile) {
        try MediaShelfSource(id: id, title: "Practice", media: Data(), subtitles: Data(), cues: cues.cues, selection: 0, offset: 0)
    }
    #expect(throws: LocalTrackError.invalidFile) {
        try MediaShelfSource(id: id, title: "Practice", videoID: "QATest01234", cues: cues.cues, selection: 88, offset: 0)
    }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = MediaShelf(directory: directory)
    try await store.save(source)
    await #expect(throws: LocalTrackError.invalidFile) {
        _ = try await store.resolve(.init(sourceID: id, line: 1, youtube: false))
    }
}

@Test func mediaCardOriginsRoundTripWithoutPathsOrExternalLinks() {
    let position = MediaShelfPosition(sourceID: UUID(), line: 2, youtube: false)
    for origin in [MediaCardOrigin.film("films:0-2"), .saved(position)] {
        #expect(MediaCardOrigin(origin.encoded) == origin)
    }
    for text in ["speakly-film/films:0--1", "speakly-film/https://example.invalid/path", "speakly-media/v/1/0",
                 "speakly-media/f/" + position.sourceID.uuidString + "/10000", "note from another app"] {
        #expect(MediaCardOrigin(text) == nil)
    }
    #expect(MediaDictation.supports(["A small caption."]))
    #expect(!MediaDictation.supports(Array(repeating: "A long scene.", count: 17)))
}

@Test func savedTimedSceneResumesItsExactBoundsButACaptionHitOpensOnlyThatLine() throws {
    let data = Data("""
    WEBVTT

    00:02.000 --> 00:08.000
    Could you show us the correct platform?

    00:08.200 --> 00:15.000
    Certainly, the train stops on the left.
    """.utf8)
    let captions = try YouTubeCaptions(data: data)
    let scene = try #require(captions.scenes.first)
    let source = try MediaShelfSource(id: UUID(), title: "Saved rail lesson", videoID: "QATest01234",
                                     cues: captions.cues, selection: scene.cueIndices.lowerBound, offset: -5,
                                     sceneEnd: scene.cueIndices.upperBound)
    let resumed = try YouTubeCaptions(saved: source)
    for query in ["", "rail lesson"] {
        let hit = try #require(source.positions(query).first)
        #expect(try resumed.restoredLocation(hit, source: source) == .scene(0))
        #expect(resumed.scenes[0].start == 2 && resumed.scenes[0].end == 15 && source.offset == -5)
    }
    let firstLine = try #require(source.positions("correct platform").first)
    let nextLine = try #require(source.positions("train stops").first)
    let alike = try MediaShelfSource(id: UUID(), title: "Correct platform", videoID: "QATest01234", cues: captions.cues,
                                    selection: 0, offset: 0, sceneEnd: 2)
    #expect(alike.positions("correct platform").map(\.resumeSelection) == [true, false])
    #expect(try resumed.restoredLocation(firstLine, source: source) == .line(0))
    #expect(try resumed.restoredLocation(nextLine, source: source) == .line(1))
    #expect(throws: LocalTrackError.invalidFile) {
        try MediaShelfSource(id: UUID(), title: "Bad interval", videoID: "QATest01234", cues: captions.cues,
                             selection: 0, offset: 0, sceneEnd: 7)
    }
}

@Test func privateMediaRetryCountAndQueueStayInSyncForFileAndSpecificVideoScene() async throws {
    let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = MediaShelf(directory: directory)
    let track = try LocalTrack(id: UUID(), subtitles: Data(shelfFixture.utf8), duration: 9, join: false)
    let file = try MediaShelfSource(id: UUID(), title: "File", media: Data([1]), subtitles: Data([2]),
        mediaDigest: String(repeating: "c", count: 64), cues: track.cues, selection: 0, offset: 0)
    let timed = try YouTubeCaptions(data: Data("""
    WEBVTT

    00:02 --> 00:08
    Could you show us the correct platform?

    00:08.200 --> 00:15
    Certainly, the train stops on the left.
    """.utf8))
    let video = try MediaShelfSource(id: UUID(), title: "Video", videoID: "QATest01234", cues: timed.cues, selection: 1, offset: 0)
    let fileLine = MediaShelfPosition(sourceID: file.id, line: 1, youtube: false)
    let clip = MediaShelfPosition(sourceID: video.id, line: 0, youtube: true, retryEnd: 2)
    // An unsaved source cannot persist a mistake; errors never carry answers or URLs.
    await #expect(throws: LocalTrackError.invalidFile) { try await store.record(fileLine, exact: false, offset: 2) }
    try await store.save(file); try await store.save(video)
    try await store.record(fileLine, exact: false, offset: 3)
    try await store.record(clip, exact: false, offset: -3)
    try await store.record(clip, exact: false, offset: -2)
    let cold = MediaShelf(directory: directory)
    let queued = try await cold.due()
    let count = try await cold.retryCount()
    #expect(queued.count == count && count == 2)
    let retriedVideo = try #require(queued.first(where: { $0.id.youtube })?.id)
    let destination = try YouTubeCaptions.RestoredPassage(source: video, position: retriedVideo)
    #expect(destination.offset == -2 && destination.opensDictation)
    #expect(destination.location == .scene(0) && destination.clip.id == "QATest01234")
    // Updating the saved cursor alone must not erase the outstanding scene.
    try await cold.save(video)
    try await cold.record(retriedVideo, exact: true, offset: -2)
    let afterRestart = MediaShelf(directory: directory)
    let afterCorrection = try await afterRestart.due()
    let correctedCount = try await afterRestart.retryCount()
    #expect(afterCorrection.count == correctedCount && correctedCount == 1 && afterCorrection[0].id.sourceID == file.id)
    let keptSource = try await afterRestart.resolve(.init(sourceID: video.id, line: 1, youtube: true))
    #expect(keptSource.id == video.id && keptSource.lines[1].text == timed.cues[1].text)
    try await store.remove(file.id)
    let empty = try await afterRestart.due()
    let finalCount = try await afterRestart.retryCount()
    #expect(empty.isEmpty && finalCount == 0)
    let bad = MediaShelfPosition(sourceID: video.id, line: 0, youtube: true, retryEnd: 1)
    await #expect(throws: LocalTrackError.subtitles) { try await store.record(bad, exact: false, offset: 0) }
}
