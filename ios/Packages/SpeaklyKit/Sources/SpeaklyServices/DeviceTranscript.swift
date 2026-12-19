#if os(iOS)
import AVFoundation
import Foundation
import SpeaklyCore
import Speech

// AVAudioPCMBuffer does not model a frozen buffer. Only the producer writes
// these buffers, before handoff to Speech. No file or URL ever leaves memory.
private final class SpeechInput: @unchecked Sendable {
    private let chunks: [AVAudioPCMBuffer]

    private init(_ chunks: [AVAudioPCMBuffer]) { self.chunks = chunks }

    @concurrent static func make(_ audio: CapturedSpeech) async throws -> SpeechInput {
        guard let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Double(audio.rate),
                                         channels: 1, interleaved: false) else {
            throw LocalTranscriptError.invalidAudio
        }
        var result: [AVAudioPCMBuffer] = []
        let strideCount = audio.rate / 4
        for start in stride(from: 0, to: audio.frames, by: strideCount) {
            try Task.checkCancellation()
            let count = min(strideCount, audio.frames - start)
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
                  let target = buffer.int16ChannelData?[0] else {
                throw LocalTranscriptError.invalidAudio
            }
            buffer.frameLength = AVAudioFrameCount(count)
            let offset = audio.wav.startIndex + 44 + 2 * start
            let raw = UnsafeMutableRawBufferPointer(start: target, count: 2 * count)
            guard audio.wav.copyBytes(to: raw, from: offset..<(offset + 2 * count)) == count * 2 else {
                throw LocalTranscriptError.invalidAudio
            }
            result.append(buffer)
        }
        return SpeechInput(result)
    }

    @MainActor func append(to request: SFSpeechAudioBufferRecognitionRequest) async throws {
        for chunk in chunks {
            try Task.checkCancellation()
            request.append(chunk)
            await Task.yield()
        }
        request.endAudio()
    }
}

/// One owner per explicit tap. There is intentionally no online fallback, URL
/// recognizer or second attempt that could silently remove the local-only flag.
@MainActor
final class DeviceTranscript {
    private var recognizer: SFSpeechRecognizer?
    private var running: SFSpeechRecognitionTask?
    private var producer: Task<Void, Never>?
    private var timeout: Task<Void, Never>?
    private var sequence = UUID()
    private var pending: CheckedContinuation<String, any Error>?

    func read(_ data: Data, requestPermission: Bool) async throws -> String {
        try Task.checkCancellation()
        // Reject oversize/invalid WAV before requesting permission or making buffers.
        let segments = try CapturedSpeech.segments(data)
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              recognizer.locale.identifier.replacingOccurrences(of: "_", with: "-").lowercased() == "en-us",
              recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
            throw LocalTranscriptError.unavailable
        }
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            guard requestPermission else { throw LocalTranscriptError.permission }
            let granted: Bool = await withCheckedContinuation { reply in
                SFSpeechRecognizer.requestAuthorization { @Sendable status in
                    reply.resume(returning: status == .authorized)
                }
            }
            guard granted else { throw LocalTranscriptError.permission }
        }
        try Task.checkCancellation()
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            throw LocalTranscriptError.permission
        }
        var text: [String] = []
        for segment in segments {
            try Task.checkCancellation()
            text.append(try await readSegment(segment, recognizer: recognizer))
        }
        try Task.checkCancellation()
        let complete = text.joined(separator: " ")
        guard complete.utf16.count <= LocalComparison.maximumDraftUnits else { throw LocalTranscriptError.noResult }
        return complete
    }

    private func readSegment(_ audio: CapturedSpeech, recognizer: SFSpeechRecognizer) async throws -> String {
        let ticket = UUID()
        sequence = ticket
        let input = try await SpeechInput.make(audio)
        try Task.checkCancellation()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        request.taskHint = .dictation
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { reply in
                guard recognizer.supportsOnDeviceRecognition, recognizer.isAvailable,
                      request.requiresOnDeviceRecognition else {
                    reply.resume(throwing: LocalTranscriptError.unavailable)
                    return
                }
                self.recognizer = recognizer
                pending = reply
                running = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
                    let transcript = result?.isFinal == true
                        ? result?.bestTranscription.formattedString.trimmingCharacters(in: .whitespacesAndNewlines)
                        : nil
                    guard transcript != nil || error != nil else { return }
                    Task { @MainActor [weak self] in
                        if let transcript, !transcript.isEmpty, transcript.utf16.count <= LocalComparison.maximumDraftUnits {
                            self?.finish(ticket, .success(transcript))
                        } else {
                            self?.finish(ticket, .failure(LocalTranscriptError.noResult))
                        }
                    }
                }
                producer = Task { @MainActor [weak self] in
                    do { try await input.append(to: request) }
                    catch { self?.finish(ticket, .failure(CancellationError())) }
                }
                timeout = Task { @MainActor [weak self] in
                    do { try await Task.sleep(for: .seconds(55)) } catch { return }
                    self?.finish(ticket, .failure(LocalTranscriptError.timeout))
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.finish(ticket, .failure(CancellationError())) }
        }
    }

    private func finish(_ ticket: UUID, _ result: Result<String, any Error>) {
        guard sequence == ticket, let reply = pending else { return }
        pending = nil
        producer?.cancel()
        timeout?.cancel()
        running?.cancel()
        producer = nil
        timeout = nil
        running = nil
        recognizer = nil
        reply.resume(with: result)
    }
}
#endif
