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
    for invalid in ["  ", "...", String(repeating: "à", count: LocalComparison.maximumDraftUnits + 1)] {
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

@Test func localMatchReportsReferenceCountAndPenalizesExtraWords() throws {
    let exact = try LocalComparison.result(reference: "I’m travelling today!", draft: "I'm traveling today")
    #expect(exact.matchedWordCount == 3 && exact.referenceWordCount == 3 && exact.score == 100)
    let extra = try LocalComparison.result(reference: "a small coffee", draft: "a small coffee please")
    #expect(extra.matchedWordCount == 3 && extra.referenceWordCount == 3 && extra.score == 75)
    #expect(extra.corrections.map(\.kind) == [.extra])
    let replace = try LocalComparison.result(reference: "a small coffee", draft: "a hot coffee")
    #expect(replace.matchedWordCount == 2 && replace.score == 67)
    #expect(replace.corrections.first?.actual == "hot" && replace.corrections.first?.expected == "small")
    let missing = try LocalComparison.result(reference: "a small coffee", draft: "a coffee")
    #expect(missing.matchedWordCount == 2 && missing.corrections.map(\.kind) == [.missing])
}

@Test func localASRAcceptsFortyFiveSecondsButNeverTruncatesALongerTake() throws {
    func wav(_ frames: Int) -> Data {
        var data = Data()
        func le<T: FixedWidthInteger>(_ number: T) {
            var little = number.littleEndian
            withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8); le(UInt32(36 + 2 * frames))
        data.append(contentsOf: "WAVEfmt ".utf8); le(UInt32(16)); le(UInt16(1)); le(UInt16(1))
        le(UInt32(8_000)); le(UInt32(16_000)); le(UInt16(2)); le(UInt16(16))
        data.append(contentsOf: "data".utf8); le(UInt32(2 * frames)); data.append(Data(count: 2 * frames))
        return data
    }
    #expect(try CapturedSpeech(wav: wav(45 * 8_000)).frames == 45 * 8_000)
    #expect(try CapturedSpeech.segments(wav(45 * 8_000)).count == 1)
    #expect(throws: LocalTranscriptError.tooLong) { try CapturedSpeech.segments(wav(90 * 8_000 + 1)) }
    for frames in [45 * 8_000 + 1, 46 * 8_000, 90 * 8_000] {
        var original = wav(frames)
        original[44] = 1
        original[original.count - 1] = 2
        let parts = try CapturedSpeech.segments(original)
        #expect(parts.count == 2)
        #expect(parts.allSatisfy { $0.frames <= 45 * 8_000 })
        #expect(parts.reduce(0) { $0 + $1.frames } == frames)
        #expect(parts.reduce(into: Data()) { $0.append($1.wav.dropFirst(44)) } == original.dropFirst(44))
        #expect(throws: LocalTranscriptError.tooLong) { try CapturedSpeech(wav: wav(frames)) }
    }
}
