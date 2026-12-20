import Foundation
import SpeaklyCore
#if canImport(AVFoundation)
import AVFoundation
#endif

public enum ReviewWaveConversion {
    public static func localPCM(_ bytes: Data) async throws -> Data {
        let rate = try ReviewWave.validate(bytes, ready: false)
        guard bytes.count - 44 <= rate * 60 else { throw AIFailure(.audio) }
        let wave = try await prepare(bytes)
        return Data(wave.dropFirst(44))
    }

    @concurrent static func prepare(_ data: Data) async throws -> Data {
        let rate = try ReviewWave.validate(data, ready: false)
        try Task.checkCancellation()
        if rate == ReviewWave.outputRate {
            _ = try ReviewWave.validate(data, ready: true)
            return data
        }
        #if canImport(AVFoundation)
        guard let input = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Double(rate),
                                        channels: 1, interleaved: false),
              let output = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000,
                                         channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: input, to: output),
              let chunk = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: 4096)
        else { throw AIFailure(.audio) }
        converter.primeMethod = .none
        let source = ReviewSource(bytes: data, format: input)
        var result = Data(data.prefix(44))
        let maxSize = 44 + ReviewWave.maximumDuration * ReviewWave.outputRate * 2
        var done = false
        // The converter is synchronous, off the UI and microphone tap.
        for _ in 0..<256 {
            try Task.checkCancellation()
            var error: NSError?
            chunk.frameLength = 0
            let status = converter.convert(to: chunk, error: &error) { requested, status in
                source.next(requested, status)
            }
            guard error == nil, status != .error, let samples = chunk.int16ChannelData?[0] else {
                throw AIFailure(.audio)
            }
            let count = Int(chunk.frameLength)
            guard result.count + count * 2 <= maxSize else { throw AIFailure(.audio) }
            if count > 0 {
                let range = UnsafeBufferPointer(start: samples, count: count)
                result.append(contentsOf: UnsafeRawBufferPointer(range))
            }
            if status == .endOfStream { done = true; break }
        }
        guard done, source.complete else { throw AIFailure(.audio) }
        func store(_ value: Int, at index: Int) {
            var number = UInt32(value).littleEndian
            withUnsafeBytes(of: &number) { result.replaceSubrange(index..<(index + 4), with: $0) }
        }
        let size = result.count
        store(size - 8, at: 4)
        store(16_000, at: 24)
        store(32_000, at: 28)
        store(size - 44, at: 40)
        _ = try ReviewWave.validate(result, ready: true)
        return result
        #else
        throw AIFailure(.audio)
        #endif
    }
}

#if canImport(AVFoundation)
// Exclusively used by one synchronous converter. The lock guards cursor
// advancement; neither the immutable PCM nor its format escape to UI.
private final class ReviewSource: @unchecked Sendable {
    private let bytes: Data
    private let format: AVAudioFormat
    private let lock = NSLock()
    private var cursor = 44

    init(bytes: Data, format: AVAudioFormat) {
        self.bytes = bytes
        self.format = format
    }

    var complete: Bool { lock.withLock { cursor == bytes.count } }

    func next(_ packets: AVAudioPacketCount, _ status: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
        lock.withLock {
            let available = (bytes.count - cursor) / 2
            guard available > 0 else { status.pointee = .endOfStream; return nil }
            let frames = min(available, Int(packets), 16_384)
            guard frames > 0,
                  let input = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
                  let samples = input.int16ChannelData?[0] else {
                status.pointee = .noDataNow
                return nil
            }
            input.frameLength = AVAudioFrameCount(frames)
            bytes.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
                let destination = UnsafeMutableRawBufferPointer(start: samples, count: frames * 2)
                destination.copyMemory(from: UnsafeRawBufferPointer(rebasing: raw[cursor..<(cursor + frames * 2)]))
            }
            cursor += frames * 2
            status.pointee = .haveData
            return input
        }
    }
}
#endif
