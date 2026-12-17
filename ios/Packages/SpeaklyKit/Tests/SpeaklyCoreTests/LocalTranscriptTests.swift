import Foundation
import SpeaklyCore
import Testing

@Test func localFeedbackComparesWordsAndRefusesAnEmptyOrOversizedDraft() throws {
    let exact = try LocalComparison.compare(reference: "I’m travelling today.", draft: "I'm traveling today")
    #expect(exact.map(\.kind) == [.correct, .correct, .correct])
    let mismatch = try LocalComparison.compare(reference: "Can I have a coffee?", draft: "Can have a tea?")
    #expect(mismatch.map(\.kind) == [.correct, .missing, .correct, .correct, .wrong])
    #expect(mismatch.last?.expected == "coffee")
    #expect(mismatch.last?.actual == "tea")
    for invalid in ["  ", "...", String(repeating: "à", count: 801)] {
        #expect(throws: PracticeError.content) { try LocalComparison.compare(reference: "hi", draft: invalid) }
    }
}

@Test func onlyCompleteBoundedPCMFromTheRecorderIsEligibleForLocalSpeech() throws {
    let count = 4_000
    let riff: [UInt8] = [82, 73, 70, 70, 196, 15, 0, 0, 87, 65, 86, 69, 102, 109, 116, 32,
                         16, 0, 0, 0, 1, 0, 1, 0, 64, 31, 0, 0, 128, 62, 0, 0, 2, 0, 16, 0,
                         100, 97, 116, 97, 160, 15, 0, 0]
    let bytes = Data(riff) + Data(count: count)
    let input = try CapturedSpeech(wav: bytes)
    #expect(input.rate == 8_000)
    #expect(input.frames == 2_000)
    for offset in [0, 4, 8, 16, 20, 22, 24, 28, 32, 34, 36, 40] {
        var damaged = bytes
        damaged[offset] ^= 1
        #expect(throws: LocalTranscriptError.invalidAudio) { try CapturedSpeech(wav: damaged) }
    }
    for truncated in [Data(), Data(bytes.prefix(44)), Data(bytes.dropLast())] {
        #expect(throws: LocalTranscriptError.invalidAudio) { try CapturedSpeech(wav: truncated) }
    }
}
