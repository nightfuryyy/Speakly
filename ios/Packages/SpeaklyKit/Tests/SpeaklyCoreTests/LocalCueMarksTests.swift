import Foundation
import SpeaklyCore
import Testing

@Test func localCueMarksAreExplicitAndAudioScoped() throws {
    let srt = Data("00:00:01,250 --> 00:00:02,000\nPractice this.\n\n00:03 --> 00:04\nAnd this.".utf8)
    let first = try LocalTrack(id: UUID(), subtitles: srt, duration: 10, join: false)
    let later = try LocalTrack(id: UUID(), subtitles: srt, duration: 10, join: false)
    let digest = String(repeating: "4", count: 64)
    var values = LocalCueMarks()
    #expect(values.markedIndices(first, digest: digest).isEmpty)
    try values.toggle(first, index: 0, digest: digest)
    let bytes = try values.encoded()
    let text = String(decoding: bytes, as: UTF8.self)
    #expect(text.contains("1250"))
    #expect(!text.contains("Practice"))
    #expect(!text.contains(first.id.uuidString))
    var reloaded = try LocalCueMarks(data: bytes)
    #expect(reloaded.markedIndices(later, digest: digest) == [0])
    #expect(reloaded.markedIndices(later, digest: String(repeating: "a", count: 64)).isEmpty)
    try reloaded.toggle(later, index: 0, digest: digest)
    #expect(reloaded.isEmpty)
}

@Test func localCueMarksRejectBadIndicesNamesVersionsAndDuplicateTimes() throws {
    let input = Data("00:01 --> 00:02\nHello.".utf8)
    let track = try LocalTrack(id: UUID(), subtitles: input, duration: 3, join: false)
    var values = LocalCueMarks()
    let digest = String(repeating: "a", count: 64)
    #expect(throws: LocalTrackError.invalidFile) {
        try values.toggle(track, index: 0, digest: "filename.wav")
    }
    #expect(throws: LocalTrackError.invalidFile) {
        try values.toggle(track, index: 1, digest: digest)
    }
    let duplicate = Data("{\"schema\":1,\"positions\":{\"\(digest)\":[1,1]}}".utf8)
    #expect(throws: LocalTrackError.invalidFile) { try LocalCueMarks(data: duplicate) }
    #expect(throws: LocalTrackError.invalidFile) { try LocalCueMarks(data: Data(#"{"schema":2,"positions":{}}"#.utf8)) }
}

@Test func mediaExportDecodesAndCoversPublicExercises() throws {
    let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { directory, _ in directory.deletingLastPathComponent() }
    let input = try Data(contentsOf: root.appendingPathComponent("Generated/Media/library.json"))
    let library = try MediaLibrary.decode(input)
    #expect(library.films.count == 8)
    #expect(library.films.flatMap(\.cues).count == 78)
    #expect(library.songs.compactMap(\.melody).count == 4)
    #expect(library.songs.flatMap(\.cloze).count == 15)
    #expect(library.watch.filter { $0.matches("film") }.count == 12)
    #expect(library.watch.filter { $0.matches("lesson") }.count == 12)
    #expect(library.dialogues.count == 24)
    for item in library.dialogues {
        let result = try MediaDictation.check(item.lines, answer: item.lines.joined(separator: " "))
        #expect(result.score == 100)
    }
}
