import Foundation
import SpeaklyCore
@testable import SpeaklyServices
import Testing

private func retellHeader(_ bytes: Data, _ index: Int) -> Int {
    (0..<4).reduce(0) { $0 | (Int(bytes[index + $1]) << (8 * $1)) }
}

@Test func retellEveryRoundProducesExactlyItsDurationAndBoundsReplayMemory() async throws {
    var run = AdvancedRetell()
    let expected: [RecordingWindow] = [.retellFour, .retellThree, .retellTwo, .retellTwo]
    // Deliberately choose both non-integral (44.1 -> 16 kHz) and high-rate
    // hardware. Non-divisor callback lengths test carry state across taps.
    for (i, inputRate) in [44_100, 192_000, 8_000, 48_000].enumerated() {
        let window = run.recordingWindow
        #expect(window == expected[i])
        let take = try Take(sampleRate: Double(inputRate), window: window)
        #expect(take.replayOnly)
        let step = 3_201
        let stereo: [Float] = (0..<(step * 2)).map { $0.isMultiple(of: 2) ? 0.5 : -1.0 }
        let total = inputRate * run.seconds
        stereo.withUnsafeBufferPointer { input in
            var left = total - 1
            while left > 0 {
                let n = min(left, step)
                take.append(input.baseAddress, frames: UInt32(n), stride: 2)
                left -= n
            }
            #expect(!take.full)
            take.append(input.baseAddress, frames: 1, stride: 2)
            #expect(take.full)
            take.append(input.baseAddress?.advanced(by: 1), frames: UInt32(step), stride: 2)
        }
        let bytes = try await take.wav(), rate = min(inputRate, 16_000)
        try #require(bytes.count == 44 + rate * run.seconds * 2)
        #expect(bytes.count <= 7_680_044 && retellHeader(bytes, 24) == rate)
        #expect(retellHeader(bytes, 40) == bytes.count - 44)
        for n in [44, 44 + 2 * rate, bytes.count - 2] {
            #expect(bytes[n] == 0xff && bytes[n + 1] == 0x3f)
        }
        run.finish(elapsed: run.seconds); run.advance()
    }
    #expect(AdvancedRetell(gentle: true).recordingWindow == .retellGentle)
    let normal = try Take(sampleRate: 8_000, window: .sentence)
    #expect(!normal.replayOnly)
}

@Test func retellEarlyStopRetainsFractionTimingAndRejectsEmptyOrSilentCapture() async throws {
    let take = try Take(sampleRate: 44_100, window: .retellGentle)
    await #expect(throws: PracticeError.silent) { _ = try await take.wav() }
    let silent = [Float](repeating: .nan, count: 22_050)
    silent.withUnsafeBufferPointer { take.append($0.baseAddress, frames: UInt32($0.count), stride: 1) }
    await #expect(throws: PracticeError.silent) { _ = try await take.wav() }
    let sound = [Float](repeating: -0.5, count: 22_050)
    sound.withUnsafeBufferPointer { take.append($0.baseAddress, frames: UInt32($0.count), stride: 1) }
    let bytes = try await take.wav()
    #expect(!take.full && bytes.count == 44 + 16_000 * 2)
    #expect(bytes[44] == 0 && bytes[45] == 0)
    #expect(bytes[bytes.count - 2] == 0x01 && bytes[bytes.count - 1] == 0xc0)
    // Early stop does not make a replay-only round eligible for short-take ASR or review.
    var completed = CompletedPracticeTake(Data([7]), replayOnly: false)
    #expect(completed.ordinaryBytes == Data([7]))
    completed = .imported(Data([8]))
    #expect(completed.localSpeechBytes == Data([8]))
    #expect(completed.replayBytes == Data([8]) && completed.ordinaryBytes == nil)
    completed = CompletedPracticeTake(bytes, replayOnly: take.replayOnly)
    #expect(completed.replayBytes == bytes && completed.ordinaryBytes == nil)
    sound.withUnsafeBufferPointer { samples in
        for _ in 0..<58 { take.append(samples.baseAddress, frames: UInt32(samples.count), stride: 1) }
    }
    let fullGentle = try await take.wav()
    #expect(take.full && fullGentle.count == 44 + 16_000 * 30 * 2)
    #expect(throws: PracticeError.unavailable) { _ = try Take(sampleRate: .infinity, window: .retellFour) }
}
