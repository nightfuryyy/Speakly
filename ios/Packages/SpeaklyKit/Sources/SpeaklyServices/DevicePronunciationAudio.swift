#if os(iOS)
import AVFoundation
import Foundation
import SpeaklyCore

/// Local playback only. The microphone is handled by the same bounded,
/// in-memory capture service used for the first lesson.
@MainActor
public final class DevicePronunciationAudio: NSObject, PronunciationAudio, AVSpeechSynthesizerDelegate, AVAudioPlayerDelegate {
    public let recorder: any PracticeAudio
    private let root: URL
    private let session = AVAudioSession.sharedInstance()
    private let voice = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var utterance: AVSpeechUtterance?
    private var completed: Bool?
    private var lastSpeechProgress: ContinuousClock.Instant?
    private var preparing = false
    private var active = false
    private var generation: UInt64 = 0

    public init(root: URL) {
        self.root = root.standardizedFileURL
        recorder = DeviceAudio(content: root)
        super.init()
        voice.delegate = self
        for name in [AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification,
                     AVAudioSession.mediaServicesWereResetNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(routeChanged(_:)), name: name, object: nil)
        }
    }

    @objc private nonisolated func routeChanged(_ notification: Notification) {
        if notification.name == AVAudioSession.routeChangeNotification {
            guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
            switch reason {
            // Not .routeConfigurationChange: a Bluetooth headset switching profiles is not a device change.
            case .newDeviceAvailable, .oldDeviceUnavailable, .noSuitableRouteForCategory:
                break
            default: return
            }
        } else if notification.name == AVAudioSession.interruptionNotification {
            guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  raw == AVAudioSession.InterruptionType.began.rawValue else { return }
        }
        Task { @MainActor [weak self] in
            guard let self, active || preparing else { return }
            stop()
            recorder.onInterruption?()
        }
    }

    public func stop() {
        generation &+= 1
        preparing = false
        player?.stop()
        player = nil
        utterance = nil
        lastSpeechProgress = nil
        completed = nil
        voice.stopSpeaking(at: .immediate)
        if active {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            active = false
        }
    }

    public func source(for sample: PronunciationSample) -> PronunciationSampleSource {
        if SampleAudio.bundled.player(sample.text) != nil { return .bundled }
        // Catalog clip IDs are present even in the device-voice-only build.
        guard let path = sample.clip, audioFile(path) != nil else { return .deviceUS }
        return .bundled
    }

    public func play(_ sample: PronunciationSample, slow: Bool) async throws {
        try await play(sample, rate: slow ? 0.82 : 1)
    }

    public func play(_ sample: PronunciationSample, pace: SamplePace) async throws {
        try await play(sample, rate: Float(pace.rawValue))
    }

    private func play(_ sample: PronunciationSample, rate: Float) async throws {
        try Task.checkCancellation()
        stop()
        let ticket = generation
        defer { if ticket == generation { stop() } }
        preparing = true
        let audio: AVAudioPlayer?
        if let path = sample.clip, let file = audioFile(path),
           let reference = try? AVAudioPlayer(contentsOf: file) {
            audio = reference
        } else {
            audio = await SampleAudio.bundled.preferredPlayer(sample.text)
            try Task.checkCancellation()
            guard ticket == generation else { throw CancellationError() }
        }
        preparing = false
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        active = true
        let clock = ContinuousClock()
        let started = clock.now
        var timeout: Duration = .seconds(20)
        if let next = audio {
            player = next
            next.delegate = self
            next.enableRate = true
            next.rate = rate
            let duration = next.duration / Double(next.rate)
            guard duration.isFinite, duration >= 0 else { throw PracticeError.unavailable }
            timeout = .seconds(max(20, duration + 5))
            guard next.prepareToPlay(), next.play() else { throw PracticeError.unavailable }
        } else {
            guard let selected = DeviceVoices.sample() else {
                throw PracticeError.unavailable
            }
            let next = AVSpeechUtterance(string: sample.text)
            next.voice = selected
            next.rate = min(AVSpeechUtteranceMaximumSpeechRate,
                            max(AVSpeechUtteranceMinimumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * rate))
            utterance = next
            voice.speak(next)
        }
        // Neither cancellation nor a route change counts as hearing a word.
        while completed == nil {
            try await Task.sleep(for: .milliseconds(40))
            guard ticket == generation else { throw CancellationError() }
            // Leave long utterances time to finish while their synthesizer is making progress.
            if completed == nil, clock.now >= (lastSpeechProgress ?? started).advanced(by: timeout) {
                throw PracticeError.unavailable
            }
        }
        try Task.checkCancellation()
        guard ticket == generation else { throw CancellationError() }
        guard completed == true else { throw PracticeError.interrupted }
    }

    private func audioFile(_ path: String) -> URL? {
        guard path.hasPrefix("audio/"), path.hasSuffix(".mp3"),
              !path.contains(".."), !path.contains("\\") else { return nil }
        let file = root.appendingPathComponent(path).resolvingSymlinksInPath()
        let directory = root.resolvingSymlinksInPath().appendingPathComponent("audio").path + "/"
        guard file.path.hasPrefix(directory), FileManager.default.isReadableFile(atPath: file.path)
        else { return nil }
        return file
    }

    private func mark(_ identifier: ObjectIdentifier, success: Bool) {
        if let utterance, identifier == ObjectIdentifier(utterance) { completed = success }
        if let player, identifier == ObjectIdentifier(player) { completed = success }
    }

    public nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let identifier = ObjectIdentifier(player)
        Task { @MainActor [weak self] in self?.mark(identifier, success: flag) }
    }

    public nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        let identifier = ObjectIdentifier(player)
        Task { @MainActor [weak self] in self?.mark(identifier, success: false) }
    }

    public nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString characterRange: NSRange,
        utterance: AVSpeechUtterance
    ) {
        let identifier = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            guard let self, let current = self.utterance, ObjectIdentifier(current) == identifier else { return }
            lastSpeechProgress = ContinuousClock.now
        }
    }

    public nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance
    ) {
        let identifier = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in self?.mark(identifier, success: true) }
    }

    public nonisolated func speechSynthesizer(
        _ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance
    ) {
        let identifier = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in self?.mark(identifier, success: false) }
    }
}
#endif
