import CaptureBuffer
import Foundation
import SpeaklyCore

/// Local replay only: at most 7,680,000 PCM bytes regardless of the input
/// rate. The original short recording and speech/export formats do not change.
final class RetellTake: @unchecked Sendable {
    private let buffer: OpaquePointer
    let rate: UInt32

    init(inputRate: UInt32, window: RecordingWindow) throws {
        guard window.isRetell, let buffer = sp_retell_allocate(inputRate, UInt32(window.rawValue))
        else { throw PracticeError.unavailable }
        self.buffer = buffer
        rate = min(16_000, inputRate)
    }

    deinit { sp_retell_release(buffer) }
    var full: Bool { sp_retell_full(buffer) != 0 }
    func append(_ channel: UnsafePointer<Float>?, frames: UInt32, stride: UInt32) {
        sp_retell_push(buffer, channel, frames, stride)
    }

    // Never run on the realtime thread. Check speech energy in bounded windows
    // and copy the completed PCM once, instead of appending millions of samples.
    @concurrent func wav() async throws -> Data {
        try Task.checkCancellation()
        let count = Int(sp_retell_count(buffer)), hz = Int(rate)
        guard count >= hz / 4, let source = sp_retell_pcm(buffer) else { throw PracticeError.silent }
        let step = hz / 50
        var voiced = 0, index = 0
        while index + step <= count && voiced < hz / 10 {
            try Task.checkCancellation()
            var energy: Int64 = 0
            for n in index..<(index + step) {
                let sample = Int64(Int16(bitPattern: UInt16(source[2*n]) | UInt16(source[2*n + 1]) << 8))
                energy += sample * sample
            }
            // Same 20 ms windows and RMS threshold as the normal capture path.
            if Double(energy) >= Double(step) * 32_767 * 32_767 * 0.000_004 { voiced += step }
            index += step
        }
        guard voiced >= hz / 10 else { throw PracticeError.silent }
        var data = Data(capacity: 44 + 2 * count)
        func put<T: FixedWidthInteger>(_ input: T) {
            var value = input.littleEndian
            withUnsafeBytes(of: &value) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8); put(UInt32(36 + 2 * count))
        data.append(contentsOf: "WAVEfmt ".utf8); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(rate); put(rate * 2); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: "data".utf8); put(UInt32(2 * count))
        data.append(source, count: count * 2)
        try Task.checkCancellation()
        return data
    }
}

/// One completed allocation. The recorder cannot accidentally retain both an
/// old ordinary WAV and a retell as concurrent "latest" recordings.
enum CompletedPracticeTake: Sendable {
    case normal(Data), retell(Data), imported(Data)

    init(_ bytes: Data, replayOnly: Bool) { self = replayOnly ? .retell(bytes) : .normal(bytes) }
    var replayBytes: Data {
        switch self { case .normal(let bytes), .retell(let bytes), .imported(let bytes): bytes }
    }
    var ordinaryBytes: Data? {
        switch self { case .normal(let bytes): bytes; case .retell, .imported: nil }
    }
    var localSpeechBytes: Data? {
        switch self { case .normal(let bytes), .imported(let bytes): bytes; case .retell: nil }
    }
}
