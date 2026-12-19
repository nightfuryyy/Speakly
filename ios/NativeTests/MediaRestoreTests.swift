import Foundation
import SpeaklyCore
import SpeaklyServices
import Testing

/// Real candidate preparation/AVAsset inspection; no user Files, network, or playback session.
@MainActor @Test func rejectedSavedMediaCandidateKeepsOriginalOpenAndPlayableByID() async throws {
    let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    func wav(_ name: String, pitch: Int) throws -> URL {
        let url = directory.appendingPathComponent(name + ".wav")
        try MediaMelody(bpm: 60, rows: [[pitch, 65, 67, 0, 69, 0]]).wave().write(to: url)
        return url
    }
    func vtt(_ name: String, phrase: String) throws -> URL {
        let url = directory.appendingPathComponent(name + ".vtt")
        try Data(("WEBVTT\n\n00:00.300 --> 00:01.400\n" + phrase).utf8).write(to: url)
        return url
    }
    let movie = try wav("first", pitch: 64), alternate = try wav("second", pitch: 74)
    let caption = try vtt("first", phrase: "The first source is active.")
    let changed = try vtt("changed", phrase: "An unrelated replacement.")
    let service = DeviceLocalMediaService()
    defer { service.close() }
    let active = try await service.open(media: movie, subtitles: caption, join: false)
    let digest = try #require(service.openedMediaDigest)
    let source = try MediaShelfSource(id: UUID(), title: "Private test", media: Data([1]), subtitles: Data([2]),
                                     mediaDigest: digest, cues: active.cues, selection: 0, offset: 2)
    for pair in [(alternate, caption), (movie, changed)] {
        await #expect(throws: LocalTrackError.invalidFile) {
            _ = try await service.reopen(media: pair.0, subtitles: pair.1, source: source, line: 0)
        }
        #expect(service.openedMediaDigest == digest)
        // Querying the same session ID succeeds only if the previous non-discarded copy is still current.
        _ = try await service.marks(for: active.id, toggling: nil)
    }
    let (restored, line) = try await service.reopen(media: movie, subtitles: caption, source: source, line: 0)
    #expect(restored.id != active.id && restored.cues[line].text == active.cues[0].text)
}
