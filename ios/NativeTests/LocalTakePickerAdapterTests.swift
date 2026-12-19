import Foundation
import SpeaklyCore
import SpeaklyServices
import Testing

/// Synthetic PCM only: exercise the AVAudioFile decoding path without mic or Speech permission.
@MainActor @Test func pickerAudioValidatesBeforeReplacingAndNeverEntersApprovedReview() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    func wav(_ name: String, frames: Int, audible: Bool) throws -> URL {
        var data = Data()
        func le<T: FixedWidthInteger>(_ number: T) {
            var v = number.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8); le(UInt32(36 + 2 * frames))
        data.append(contentsOf: "WAVEfmt ".utf8); le(UInt32(16)); le(UInt16(1)); le(UInt16(1))
        le(UInt32(8000)); le(UInt32(16000)); le(UInt16(2)); le(UInt16(16))
        data.append(contentsOf: "data".utf8); le(UInt32(frames * 2))
        for i in 0..<frames { le(Int16(audible && i % 20 < 10 ? 9000 : 0)) }
        let url = directory.appendingPathComponent(name)
        try data.write(to: url)
        return url
    }
    let selected = try wav("speech.wav", frames: 8000, audible: true)
    let audio = DeviceAudio(content: directory)
    try await audio.importTake(from: selected, window: .sentence)
    let first = try audio.exportLocalTake()
    #expect(audio.hasTake && first.count == 16044)
    #expect(throws: (any Error).self) { try audio.takeForApprovedReview() }
    let broken = directory.appendingPathComponent("broken.wav")
    try Data([1, 2, 3]).write(to: broken)
    let long = try wav("long.wav", frames: 46 * 8000, audible: true)
    let quiet = try wav("quiet.wav", frames: 8000, audible: false)
    for rejected in [broken, long, quiet] {
        await #expect(throws: (any Error).self) { try await audio.importTake(from: rejected, window: .sentence) }
        #expect(try audio.exportLocalTake() == first)
    }
    audio.clear()
    #expect(!audio.hasTake)
}
