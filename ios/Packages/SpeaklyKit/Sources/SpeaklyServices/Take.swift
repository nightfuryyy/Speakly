import CaptureBuffer
import Foundation
import SpeaklyCore
#if os(iOS)
import AVFoundation

// One writer: the input tap. The C buffer publishes completed frames with
// acquire/release and never overwrites a published frame. Capturing this
// wrapper, not the service, keeps the allocation alive until the tap returns.
final class Take: @unchecked Sendable {
    private let memory: OpaquePointer
    let rate: UInt32

    init(sampleRate: Double) throws {
        guard (8_000...192_000).contains(sampleRate), sampleRate.isFinite,
              let memory = sp_allocate(UInt32(sampleRate.rounded()) * 45) else {
            throw PracticeError.unavailable
        }
        self.memory = memory
        rate = UInt32(sampleRate.rounded())
    }

    deinit { sp_release(memory) }

    func append(_ input: AVAudioPCMBuffer) {
        guard let channel = input.floatChannelData?[0] else { return }
        sp_push(memory, channel, input.frameLength, UInt32(input.stride))
    }

    var full: Bool { sp_is_full(memory) != 0 }

    // Run outside UI and realtime audio callbacks. WAV stays in memory.
    @concurrent func wav() async throws -> Data {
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
#endif
