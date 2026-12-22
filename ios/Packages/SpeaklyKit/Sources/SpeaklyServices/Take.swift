import CaptureBuffer
import Foundation
import SpeaklyCore
#if os(iOS)
import AVFoundation
#endif

// One writer: the input tap. The C buffer publishes completed frames with
// acquire/release and never overwrites a published frame. Capturing this
// wrapper, not the service, keeps the allocation alive until the tap returns.
final class Take: @unchecked Sendable {
    private let memory: OpaquePointer?
    private let retell: RetellTake?
    var replayOnly: Bool { retell != nil }
    let rate: UInt32

    init(sampleRate: Double, window: RecordingWindow) throws {
        let frames = try window.frameLimit(sampleRate: sampleRate)
        if window.isRetell {
            let bounded = try RetellTake(inputRate: UInt32(sampleRate.rounded()), window: window)
            memory = nil
            retell = bounded
            rate = bounded.rate
            return
        }
        retell = nil
        guard let memory = sp_allocate(frames) else {
            throw PracticeError.unavailable
        }
        self.memory = memory
        rate = UInt32(sampleRate.rounded())
    }

    deinit { if let memory { sp_release(memory) } }

    #if os(iOS)
    func append(_ input: AVAudioPCMBuffer) {
        guard let channel = input.floatChannelData?[0] else { return }
        append(channel, frames: input.frameLength, stride: UInt32(input.stride))
    }
    #endif

    // The audio callback and the synthetic CI input use the same single-writer
    // buffer. No allocations or access to the mic are needed by this method.
    @inline(__always) func append(_ channel: UnsafePointer<Float>?, frames: UInt32, stride: UInt32) {
        if let retell { retell.append(channel, frames: frames, stride: stride) }
        else if let memory { sp_push(memory, channel, frames, stride) }
    }

    var full: Bool { if let retell { return retell.full }; return memory.map { sp_is_full($0) != 0 } ?? false }
    var level: Float { memory.map { sp_level($0) } ?? 0 }
    var capturedSeconds: Double {
        guard rate > 0 else { return 0 }
        if let memory { return Double(sp_count(memory)) / Double(rate) }
        return 0
    }

    // Run outside UI and realtime audio callbacks. WAV stays in memory.
    @concurrent func wav() async throws -> Data {
        if let retell { return try await retell.wav() }
        guard let memory else { throw PracticeError.unavailable }
        let count = Int(sp_count(memory))
        guard count >= Int(rate) / 4, let samples = sp_samples(memory) else {
            throw PracticeError.silent
        }
        var data = Data(capacity: 44 + 2 * count)
        func ascii(_ text: String) { data.append(contentsOf: text.utf8) }
        func put<T: FixedWidthInteger>(_ input: T) {
            var value = input.littleEndian
            withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
        }
        ascii("RIFF"); put(UInt32(36 + 2 * count)); ascii("WAVEfmt ")
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(rate)
        put(rate * 2); put(UInt16(2)); put(UInt16(16)); ascii("data"); put(UInt32(count * 2))
        var sum: Float = 0
        var audible = 0
        let window = Int(rate) / 50
        for index in 0..<count {
            if index.isMultiple(of: 4096) { try Task.checkCancellation() }
            let sample = samples[index]
            let value = sample.isFinite ? max(-1, min(1, sample)) : 0
            put(Int16(value * 32_767))
            sum += value * value
            if (index + 1).isMultiple(of: window) {
                if sum / Float(window) >= 0.000_004 { audible += window }
                sum = 0
            }
        }
        guard audible >= Int(rate) / 10 else { throw PracticeError.silent }
        return data
    }
}
