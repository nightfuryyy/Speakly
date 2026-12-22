import Foundation
import SpeaklyCore
@testable import SpeaklyServices
import Testing

/// CI checks the real sample buffer and encoder, not the AVAudioEngine route,
/// the user's microphone, iPhone memory pressure or a device's acoustic quality.
@Test func fullLengthSyntheticTakeUsesLeftChannelAndStopsAtNinetySeconds() async throws {
    let take = try Take(sampleRate: 48_000, window: .longAnswer)
    let interleaved: [Float] = (0..<9_600).map { $0.isMultiple(of: 2) ? 0.5 : -1.0 }
    let clock = ContinuousClock()
    let start = clock.now
    interleaved.withUnsafeBufferPointer { block in
        for _ in 0..<899 {
            take.append(block.baseAddress, frames: 4_800, stride: 2)
        }
        #expect(!take.full)
        take.append(block.baseAddress, frames: 4_800, stride: 2)
        #expect(take.full)
        // A late callback after automatic stop must not mutate sealed samples.
        take.append(block.baseAddress?.advanced(by: 1), frames: 4_800, stride: 2)
    }
    let filled = clock.now
    let wave = try await take.wav()
    let encoded = clock.now
    let expectedBytes: Int = 44 + 90 * 48_000 * MemoryLayout<Int16>.size
    try #require(wave.count == expectedBytes)
    #expect(wave.starts(with: "RIFF".utf8))
    let sampleRateBytes = Array(wave[24..<28])
    let expectedRate: [UInt8] = [0x80, 0xbb, 0, 0]
    #expect(sampleRateBytes == expectedRate)
    let sampleOffsets: [Int] = [44, 44 + 4_800 * 2, wave.count / 2, wave.count - 2]
    for index in sampleOffsets {
        #expect(wave[index] == 0xff)
        #expect(wave[index + 1] == 0x3f)
    }
    print("Synthetic 90s at 48kHz: samples=\(90 * 48_000), wavBytes=\(wave.count), fill=\(start.duration(to: filled)), wav=\(filled.duration(to: encoded))")
}

@Test func nonFiniteInputAndShortCapturesAreNotSuccessfulTakes() async throws {
    for channel in [Array(repeating: Float.nan, count: 4_800), Array(repeating: Float(1), count: 300)] {
        let take = try Take(sampleRate: 16_000, window: .sentence)
        channel.withUnsafeBufferPointer {
            take.append($0.baseAddress, frames: UInt32(channel.count), stride: 1)
        }
        await #expect(throws: PracticeError.silent) { _ = try await take.wav() }
    }
}

@Test func microphoneLevelFollowsTheLatestBlockAndRestsAtZero() throws {
    let take = try Take(sampleRate: 48_000, window: .sentence)
    #expect(take.level == 0)
    let loud = [Float](repeating: 0.5, count: 480)
    let silence = [Float](repeating: 0, count: 480)
    loud.withUnsafeBufferPointer { take.append($0.baseAddress, frames: 480, stride: 1) }
    #expect(abs(take.level - 0.5) < 0.001)
    silence.withUnsafeBufferPointer { take.append($0.baseAddress, frames: 480, stride: 1) }
    #expect(take.level == 0)
}
