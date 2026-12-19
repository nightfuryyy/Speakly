import Foundation
import SpeaklyCore

/// The same ordinary PCM WAV our Files export writes. Keep the original sample frames and
/// sample rate; a compressed/extended file is decoded separately by AVFoundation.
enum LocalPCMExport {
    static func read(_ url: URL, size: Int, window: RecordingWindow) throws -> Data? {
        guard size >= 44, size <= 32_000_000, !window.isRetell else { return nil }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        func next(_ wanted: Int) throws -> Data {
            var bytes = Data()
            while bytes.count < wanted {
                try Task.checkCancellation()
                guard let chunk = try handle.read(upToCount: wanted - bytes.count), !chunk.isEmpty else { break }
                bytes.append(chunk)
            }
            return bytes
        }
        var result = try next(44)
        guard result.count == 44 else { return nil }
        let header = [UInt8](result)
        func word(_ i: Int) -> Int { Int(header[i]) | Int(header[i + 1]) << 8 }
        func dword(_ i: Int) -> Int { word(i) | word(i + 2) << 16 }
        func tag(_ i: Int, _ text: String) -> Bool { header[i..<(i + 4)].elementsEqual(text.utf8) }
        // Other legitimate variants (e.g. stereo or LIST metadata) fall through to the decoder.
        guard tag(0, "RIFF"), tag(8, "WAVE"), tag(12, "fmt "), dword(16) == 16,
              word(20) == 1, word(22) == 1, word(34) == 16, tag(36, "data") else { return nil }
        let rate = dword(24), bytes = dword(40)
        guard (8_000...96_000).contains(rate), word(32) == 2, dword(28) == rate * 2,
              dword(4) == size - 8, bytes == size - 44, bytes.isMultiple(of: 2),
              bytes / 2 >= rate / 4, bytes / 2 <= rate * window.rawValue else { throw PracticeError.content }
        result.reserveCapacity(size)
        let block = rate / 50
        var samples = 0, audible = 0, energy: Int64 = 0
        while result.count < size {
            let count = min(8192, size - result.count)
            let data = try next(count)
            guard data.count == count else { throw PracticeError.content }
            if audible < rate / 10 {
                data.withUnsafeBytes { (b: UnsafeRawBufferPointer) in
                    for i in stride(from: 0, to: b.count, by: 2) {
                        let value = Int64(Int16(bitPattern: UInt16(b[i]) | UInt16(b[i + 1]) << 8))
                        energy += value * value
                        samples += 1
                        if samples == block {
                            if Double(energy) >= 0.000_004 * Double(block) * 32_768 * 32_768 { audible += block }
                            samples = 0; energy = 0
                        }
                    }
                }
            }
            result.append(data)
        }
        guard try next(1).isEmpty else { throw PracticeError.content }
        guard audible >= rate / 10 else { throw PracticeError.silent }
        try Task.checkCancellation()
        return result
    }
}

#if os(iOS)
import AVFoundation

enum LocalTakeImport {
    // Bound bytes before decode and frames while streaming. Never stage private audio on disk.
    @concurrent static func read(_ url: URL, window: RecordingWindow) async throws -> Data {
        guard url.isFileURL, !window.isRetell else { throw PracticeError.unavailable }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let meta = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard meta.isRegularFile == true, let size = meta.fileSize, (1...32_000_000).contains(size) else {
            throw PracticeError.content
        }
        if let canonical = try LocalPCMExport.read(url, size: size, window: window) { return canonical }
        let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        let format = file.processingFormat
        guard (1...2).contains(format.channelCount), (8_000...96_000).contains(format.sampleRate),
              file.length > 0 else { throw PracticeError.content }
        let limit = AVAudioFramePosition(try window.frameLimit(sampleRate: format.sampleRate))
        guard file.length <= limit else { throw PracticeError.content }
        let take = try Take(sampleRate: format.sampleRate, window: window)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096) else {
            throw PracticeError.unavailable
        }
        let declared = file.length
        var frames: AVAudioFramePosition = 0
        while frames < declared {
            try Task.checkCancellation()
            let requested = AVAudioFrameCount(min(AVAudioFramePosition(buffer.frameCapacity), declared - frames))
            buffer.frameLength = 0
            try file.read(into: buffer, frameCount: requested)
            guard buffer.frameLength > 0, buffer.frameLength <= requested else { throw PracticeError.content }
            frames += AVAudioFramePosition(buffer.frameLength)
            guard frames <= limit, let channels = buffer.floatChannelData else { throw PracticeError.content }
            if format.channelCount == 2 {
                for i in 0..<Int(buffer.frameLength) { channels[0][i] = 0.5 * (channels[0][i] + channels[1][i]) }
            }
            take.append(buffer)
        }
        guard frames == declared, file.framePosition == declared else { throw PracticeError.content }
        return try await take.wav()
    }
}
#endif
