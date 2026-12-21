#if os(iOS)
import AVFoundation
import Foundation
import SpeaklyCore

@MainActor
public final class StudyDocumentAudio: NSObject, PracticeAudio {
    private let card: LearningCard
    private let sample: Data?
    private let local: LearningAudio
    private let session = AVAudioSession.sharedInstance()
    private var player: AVAudioPlayer?
    private var playbackEnd: DevicePlaybackEnd?
    private var generation: UInt64 = 0
    public var onInterruption: (@MainActor () -> Void)?
    public var hasTake: Bool { local.hasTake }
    public var reachedLimit: Bool { local.reachedLimit }

    public init(card: LearningCard, sample: Data?, device: any PracticeAudio) {
        self.card = card
        self.sample = sample
        self.local = LearningAudio(card: card, device: device)
        super.init()
        local.onInterruption = { [weak self] in self?.onInterruption?() }
        for name in [AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification,
                     AVAudioSession.mediaServicesWereResetNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(changed(_:)), name: name, object: nil)
        }
    }

    @objc nonisolated private func changed(_ note: Notification) {
        if note.name == AVAudioSession.routeChangeNotification {
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
                  // Not .routeConfigurationChange: a Bluetooth headset switching profiles is not a device change.
                  [.oldDeviceUnavailable, .newDeviceAvailable, .noSuitableRouteForCategory].contains(reason)
            else { return }
        } else if note.name == AVAudioSession.interruptionNotification {
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
        }
        Task { @MainActor [weak self] in
            guard let self, player != nil else { return }
            cancel()
            onInterruption?()
        }
    }

    public func playSample(_ id: String) async throws {
        try await playSample(id, pace: .normal)
    }

    public func playSample(_ id: String, pace: SamplePace) async throws {
        guard id == card.id else { throw PracticeError.content }
        guard let sample else { return try await local.playSample(id, pace: pace) }
        guard sample.count <= StudyPack.limit else { throw PracticeError.content }
        try Task.checkCancellation()
        cancel()
        let ticket = generation
        // Decode the confirmed pack in memory, never from a path embedded in JSON.
        let audio = try AVAudioPlayer(data: sample, fileTypeHint: AVFileType.mp3.rawValue)
        let playback = DevicePlaybackEnd()
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        audio.enableRate = true
        audio.rate = Float(pace.rawValue)
        player = audio
        playbackEnd = playback
        defer { if ticket == generation { stopSample() } }
        try await playback.play(audio)
        try Task.checkCancellation()
        guard ticket == generation else { throw PracticeError.interrupted }
    }

    private func stopSample() {
        playbackEnd?.cancel()
        playbackEnd = nil
        guard let player else { return }
        player.stop()
        self.player = nil
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    public func cancel() { generation &+= 1; stopSample(); local.cancel() }
    public func clear() { cancel(); local.clear() }
    public func begin() async throws { try await local.begin() }
    public func begin(window: RecordingWindow) async throws { try await local.begin(window: window) }
    public func finish() async throws { try await local.finish() }
    public func replay() async throws { try await local.replay() }
    public func localTranscript() async throws -> String { try await local.localTranscript() }
    public func localTranscript(requestPermission: Bool) async throws -> String {
        try await local.localTranscript(requestPermission: requestPermission)
    }
}
#endif
