#if os(iOS)
import AVFoundation
import Foundation
import SpeaklyCore

private actor MediaWorker {
    func load(_ url: URL) throws -> MediaLibrary {
        try Task.checkCancellation()
        return try MediaLibrary.decode(Data(contentsOf: url.appendingPathComponent("library.json")))
    }

    func render(_ melody: MediaMelody, line: Int?) throws -> Data {
        try melody.wave(line: line)
    }
}

private final class MediaObservers {
    var tokens = [NSObjectProtocol]()
    deinit { for token in tokens { NotificationCenter.default.removeObserver(token) } }
}

/// One foreground playback owner; stop and generation checks cover row switches and dismissal.
@MainActor
public final class DeviceMediaService: MediaPracticeService, MediaDictationPersistence {
    private let root: URL
    private let history: ReviewSnapshotStore?
    private let onHistoryChange: @MainActor () -> Void
    private let worker = MediaWorker()
    private let session = AVAudioSession.sharedInstance()
    private let observers = MediaObservers()
    private var active = false
    private var player: AVAudioPlayer?
    private var speech: AVSpeechSynthesizer?
    private var generation: UInt64 = 0

    public init(content: URL, history: ReviewSnapshotStore? = nil,
                onHistoryChange: @escaping @MainActor () -> Void = {}) {
        root = content
        self.history = history
        self.onHistoryChange = onHistoryChange
        let center = NotificationCenter.default
        observers.tokens.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  raw == AVAudioSession.InterruptionType.began.rawValue else { return }
            Task { @MainActor [weak self] in self?.stop() }
        })
        observers.tokens.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let change = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
            switch change {
            // Not .routeConfigurationChange: a Bluetooth headset switching profiles is not a device change.
            case .oldDeviceUnavailable, .newDeviceAvailable, .noSuitableRouteForCategory:
                Task { @MainActor [weak self] in self?.stop() }
            default: break
            }
        })
    }

    public func load() async throws -> MediaLibrary {
        guard root.isFileURL else { throw PracticeError.content }
        return try await worker.load(root)
    }

    public func dictationHistory(library: MediaLibrary) async throws -> MediaDictationHistory {
        guard let history else { throw PracticeError.storage }
        return try await history.dictationHistory(library: library)
    }

    public func recordDictation(
        _ submission: MediaDictationHistory.Submission, library: MediaLibrary
    ) async throws -> MediaDictationHistory {
        guard let history else { throw PracticeError.storage }
        let current = try await history.recordDictation(submission, library: library)
        onHistoryChange()
        return current
    }

    public func stop() {
        generation &+= 1
        speech?.stopSpeaking(at: .immediate)
        speech = nil
        player?.stop()
        player = nil
        if active {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            active = false
        }
    }

    private func check(_ ticket: UInt64) throws {
        try Task.checkCancellation()
        guard generation == ticket else { throw CancellationError() }
    }

    private func activate() throws {
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        active = true
    }

    public func play(_ sound: MediaSound, speed: Double) async throws {
        try Task.checkCancellation()
        stop()
        let ticket = generation
        defer { if generation == ticket { stop() } }
        guard speed.isFinite, (0.5...1.25).contains(speed) else { throw PracticeError.content }
        switch sound {
        case .speak(let text):
            guard !text.isEmpty, text.utf8.count <= 4096 else { throw PracticeError.unavailable }
            let sample = await SampleAudio.bundled.preferredPlayer(text)
            try check(ticket)
            if let sample {
                try await playClip(sample, speed: speed, ticket: ticket)
                return
            }
            guard let voice = DeviceVoices.sample()
            else { throw PracticeError.unavailable }
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = voice
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate * Float(speed)
            let synth = AVSpeechSynthesizer()
            speech = synth
            try activate()
            synth.speak(utterance)
            // Some devices do not report speaking until the next run-loop turn.
            for _ in 0..<40 {
                if synth.isSpeaking { break }
                try await Task.sleep(for: .milliseconds(50))
                try check(ticket)
            }
            guard synth.isSpeaking else { throw PracticeError.unavailable }
            while synth.isSpeaking {
                try await Task.sleep(for: .milliseconds(50))
                try check(ticket)
            }
        case .melody(let melody, let line):
            let pcm = try await worker.render(melody, line: line)
            try check(ticket)
            let audio = try AVAudioPlayer(data: pcm)
            try await playClip(audio, speed: speed, ticket: ticket)
        }
        try check(ticket)
    }

    private func playClip(_ audio: AVAudioPlayer, speed: Double, ticket: UInt64) async throws {
        player = audio
        audio.enableRate = true
        audio.rate = Float(speed)
        try activate()
        guard audio.prepareToPlay(), audio.play() else { throw PracticeError.unavailable }
        while audio.isPlaying {
            try await Task.sleep(for: .milliseconds(50))
            try check(ticket)
        }
        try check(ticket)
    }
}
extension DeviceMediaService: MediaSpeakingSource {
    public func makeMediaSpeakingAudio() -> any PronunciationAudio {
        DevicePronunciationAudio(root: Bundle.main.bundleURL)
    }
}
#endif
