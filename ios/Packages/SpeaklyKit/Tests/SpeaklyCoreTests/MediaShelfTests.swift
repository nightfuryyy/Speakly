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
