#if os(iOS)
import AVFoundation
import Foundation
import SpeaklyCore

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
        var frames: AVAudioFramePosition = 0
        while true {
            try Task.checkCancellation()
            try file.read(into: buffer, frameCount: buffer.frameCapacity)
            guard buffer.frameLength > 0 else { break }
            frames += AVAudioFramePosition(buffer.frameLength)
            guard frames <= limit, let channels = buffer.floatChannelData else { throw PracticeError.content }
            if format.channelCount == 2 {
                for i in 0..<Int(buffer.frameLength) { channels[0][i] = 0.5 * (channels[0][i] + channels[1][i]) }
            }
            take.append(buffer)
        }
        guard frames > 0 else { throw PracticeError.content }
        return try await take.wav()
    }
}
#endif
