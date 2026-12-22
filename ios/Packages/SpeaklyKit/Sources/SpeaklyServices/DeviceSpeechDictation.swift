#if os(iOS)
import AVFoundation
import Foundation
import SpeaklyCore
import Speech

/// Live dictation for the assistant. On-device recognition only (no server fallback),
/// one session at a time, ended by the learner, a 60-second limit or any interruption.
@MainActor
public final class DeviceSpeechDictation: SpeechDictation {
    private var engine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var running: SFSpeechRecognitionTask?
    private var limit: Task<Void, Never>?
    private var eventHandler: (@MainActor (DictationEvent) -> Void)?
    private var latestText = ""
    private var ticket = UUID()
    private var observers: [NSObjectProtocol] = []

    public init() {}

    /// The request accepts buffers from the audio thread; it is only appended to there.
    private final class Feed: @unchecked Sendable {
        let request: SFSpeechAudioBufferRecognitionRequest
        init(_ request: SFSpeechAudioBufferRecognitionRequest) { self.request = request }
    }

    // Built outside MainActor isolation: the tap runs on the realtime audio thread.
    private nonisolated static func tap(_ feed: Feed) -> AVAudioNodeTapBlock {
        { buffer, _ in feed.request.append(buffer) }
    }

    public func start(onEvent: @escaping @MainActor (DictationEvent) -> Void) async throws {
        stop()
        let id = UUID()
        ticket = id
        latestText = ""
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            let _: Bool = await withCheckedContinuation { reply in
                SFSpeechRecognizer.requestAuthorization { @Sendable status in
                    reply.resume(returning: status == .authorized)
                }
            }
        }
        guard SFSpeechRecognizer.authorizationStatus() == .authorized,
              await AVAudioApplication.requestRecordPermission() else { throw SpeechDictationError.permission }
        try Task.checkCancellation()
        guard ticket == id else { throw CancellationError() }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              recognizer.supportsOnDeviceRecognition, recognizer.isAvailable else {
            throw SpeechDictationError.unavailable
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true  // Never upload audio.
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        let session = AVAudioSession.sharedInstance()
        let engine = AVAudioEngine()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.channelCount > 0, format.sampleRate > 0 else { throw SpeechDictationError.unavailable }
            input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.tap(Feed(request)))
            engine.prepare()
            try engine.start()
        } catch {
            engine.inputNode.removeTap(onBus: 0)
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            throw SpeechDictationError.unavailable
        }
        self.engine = engine
        self.request = request
        eventHandler = onEvent
        observe(id)
        running = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let isFinal = result?.isFinal == true
            let failed = error != nil
            // Apple reports plain silence as an error too: "No speech detected".
            let silent = (error as NSError?).map { $0.domain == "kAFAssistantErrorDomain" && $0.code == 1_110 } ?? false
            Task { @MainActor [weak self] in
                guard let self, self.ticket == id else { return }
                if let text, !text.isEmpty {
                    let bounded = String(text.prefix(600))
                    self.latestText = bounded
                    if !isFinal { self.eventHandler?(.partial(bounded)) }
                }
                if isFinal {
                    self.terminate(with: .final(self.latestText))
                } else if failed {
                    let heard = !self.latestText.isEmpty || silent || self.engine == nil
                    self.terminate(with: heard ? .final(self.latestText) : .failed)
                }
            }
        }
        limit = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
            guard let self, self.ticket == id else { return }
            self.terminate(with: .final(self.latestText))
        }
    }

    /// Calls, headphone changes and media resets end dictation, like a recording.
    private func observe(_ id: UUID) {
        let center = NotificationCenter.default
        let end: @Sendable (Notification) -> Void = { [weak self] note in
            if note.name == AVAudioSession.routeChangeNotification {
                guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                      let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
                      [.newDeviceAvailable, .oldDeviceUnavailable, .noSuitableRouteForCategory].contains(reason)
                else { return }
            } else if note.name == AVAudioSession.interruptionNotification {
                guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                      raw == AVAudioSession.InterruptionType.began.rawValue else { return }
            }
            Task { @MainActor [weak self] in
                guard let self, self.ticket == id else { return }
                self.terminate(with: .interrupted)
            }
        }
        observers = [AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification,
                     AVAudioSession.mediaServicesWereResetNotification].map {
            center.addObserver(forName: $0, object: nil, queue: nil, using: end)
        }
    }

    private func closeMic() {
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
        if let engine {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        engine = nil
        request?.endAudio()
        request = nil
    }

    public func finish() {
        guard running != nil else { return stop() }
        guard engine != nil else { return }  // Already finishing; keep the words on their way.
        let id = ticket
        closeMic()
        // The recognizer sends a final result shortly after endAudio; stop() runs on it or after 2 s.
        limit?.cancel()
        limit = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            guard let self, self.ticket == id else { return }
            self.terminate(with: .final(self.latestText))
        }
    }

    public func stop() {
        terminate(with: .cancelled)
    }

    private func terminate(with event: DictationEvent) {
        ticket = UUID()
        limit?.cancel()
        limit = nil
        closeMic()
        running?.cancel()
        running = nil
        latestText = ""
        let handler = eventHandler
        eventHandler = nil
        handler?(event)
    }
}
#endif
