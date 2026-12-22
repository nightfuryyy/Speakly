#if os(iOS)
import AVFoundation
import Foundation
import SpeaklyCore

private final class Observers {
    var tokens = [NSObjectProtocol]()

    deinit {
        for token in tokens { NotificationCenter.default.removeObserver(token) }
    }
}

@MainActor
public final class DeviceAudio: PracticeAudio {
    public var onInterruption: (@MainActor () -> Void)?
    public var hasTake: Bool { completedTake != nil }
    public var reachedLimit: Bool { capture?.full == true }
    public var inputLevel: Float { capture?.level ?? 0 }
    public var takeDurationSeconds: Double? { completedDuration }

    private let root: URL
    private let session = AVAudioSession.sharedInstance()
    private let observers = Observers()
    private var engine: AVAudioEngine?
    private var capture: Take?
    private var completedDuration: Double?
    private var player: AVAudioPlayer?
    private var playbackEnd: DevicePlaybackEnd?
    // Only normal completed takes may enter existing ASR / approved-review routes.
    // Retell audio is replay-only, even when the user stops early.
    private var completedTake: CompletedPracticeTake?
    private var lastGood: Data? { completedTake?.ordinaryBytes }
    private var freshRecordingForReview = false
    private var generation: UInt64 = 0
    private var activated = false

    public init(content: URL) {
        root = content
        let center = NotificationCenter.default
        observers.tokens.append(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  raw == AVAudioSession.InterruptionType.began.rawValue else { return }
            Task { @MainActor [weak self] in self?.interrupt() }
        })
        observers.tokens.append(center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
            switch reason {
            case .newDeviceAvailable, .oldDeviceUnavailable, .noSuitableRouteForCategory:
                // A headset or Bluetooth device was really connected or removed.
                Task { @MainActor [weak self] in self?.interrupt() }
            default:
                // Category and configuration changes also follow our own switch between
                // playback and recording (for example A2DP to HFP). A hardware format
                // change that stops the engine is reported separately below.
                break
            }
        })
        observers.tokens.append(center.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main
        ) { [weak self] note in
            // The engine has stopped itself. End the take instead of letting the clock
            // run over silence; ignore notifications from other engines.
            guard let source = note.object.map({ ObjectIdentifier($0 as AnyObject) }) else { return }
            Task { @MainActor [weak self] in
                guard let self, let engine = self.engine, ObjectIdentifier(engine) == source else { return }
                self.interrupt()
            }
        })
        observers.tokens.append(center.addObserver(
            forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in self?.interrupt() }
        })
    }

    private func interrupt() {
        guard activated || capture != nil || player != nil else { return }
        if capture != nil, let onInterruption {
            // The microphone is closed, but what was already said is still in memory. The owner
            // decides: `finish()` keeps it, `cancel()` drops it.
            stopInput()
            deactivate()
            onInterruption()
            return
        }
        cancel()
        onInterruption?()
    }

    private func stopInput() {
        if let engine {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
            self.engine = nil
        }
    }

    private func deactivate() {
        if activated {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            activated = false
        }
    }

    public func cancel() {
        generation &+= 1
        playbackEnd?.cancel()
        playbackEnd = nil
        player?.stop()
        player = nil
        stopInput()
        capture = nil
        deactivate()
    }

    public func clear() {
        cancel()
        completedTake = nil
        completedDuration = nil
        freshRecordingForReview = false
    }

    public func playSample(_ path: String) async throws {
        try await playSample(path, pace: .normal)
    }

    public func playSample(_ path: String, pace: SamplePace) async throws {
        let sample = try AVAudioPlayer(contentsOf: root.appendingPathComponent(path))
        sample.enableRate = true
        sample.rate = Float(pace.rawValue)
        try await play(sample)
    }

    public func localTranscript() async throws -> String { try await localTranscript(requestPermission: true) }

    public func localTranscript(requestPermission: Bool) async throws -> String {
        guard let take = completedTake?.localSpeechBytes else { throw LocalTranscriptError.noResult }
        return try await DeviceTranscript().read(take, requestPermission: requestPermission)
    }

    public func replay() async throws {
        guard let audio = completedTake?.replayBytes else { throw PracticeError.unavailable }
        try await play(AVAudioPlayer(data: audio))
    }

    private func play(_ audio: AVAudioPlayer) async throws {
        try Task.checkCancellation()
        cancel()
        let ticket = generation
        let playback = DevicePlaybackEnd()
        defer {
            if ticket == generation {
                player?.stop()
                player = nil
                playbackEnd = nil
                deactivate()
            }
        }
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        activated = true
        player = audio
        playbackEnd = playback
        try await playback.play(audio)
        try Task.checkCancellation()
        guard ticket == generation else { throw CancellationError() }
    }

    // Construct the tap outside MainActor isolation. No SwiftUI, locks, file
    // operations, format conversion, or async tasks on the realtime thread.
    private nonisolated static func makeTap(_ take: Take) -> AVAudioNodeTapBlock {
        { buffer, _ in take.append(buffer) }
    }

    public func begin() async throws { try await begin(window: .sentence) }

    public func begin(window: RecordingWindow) async throws {
        freshRecordingForReview = false
        cancel()
        let ticket = generation
        let allowed = await AVAudioApplication.requestRecordPermission()
        try Task.checkCancellation()
        guard ticket == generation else { throw CancellationError() }
        guard allowed else { throw PracticeError.microphoneDenied }
        do {
            try session.setCategory(.playAndRecord, mode: .default,
                                    options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)
            activated = true
            let nextEngine = AVAudioEngine()
            let input = nextEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.channelCount > 0, format.sampleRate > 0,
                  format.commonFormat == .pcmFormatFloat32 else {
                throw PracticeError.unavailable
            }
            let take = try Take(sampleRate: format.sampleRate, window: window)
            capture = take
            input.installTap(onBus: 0, bufferSize: 1024, format: format,
                             block: Self.makeTap(take))
            engine = nextEngine
            nextEngine.prepare()
            try nextEngine.start()
        } catch {
            cancel()
            throw PracticeError.unavailable
        }
    }

    public func finish() async throws {
        guard let take = capture else { throw PracticeError.interrupted }
        let ticket = generation
        let seconds = take.capturedSeconds
        stopInput()
        capture = nil
        deactivate()
        let bytes = try await take.wav()
        try Task.checkCancellation()
        guard ticket == generation else { throw CancellationError() }
        // A denied/silent/cancelled replacement never discards the prior take.
        completedTake = CompletedPracticeTake(bytes, replayOnly: take.replayOnly)
        completedDuration = Self.waveDuration(bytes) ?? seconds
        freshRecordingForReview = !take.replayOnly
    }

    private static func waveDuration(_ wav: Data) -> Double? {
        guard wav.count > 44 else { return nil }
        let header = [UInt8](wav.prefix(44))
        let rate = (0..<4).reduce(0) { $0 | (Int(header[24 + $1]) << (8 * $1)) }
        let dataBytes = (0..<4).reduce(0) { $0 | (Int(header[40 + $1]) << (8 * $1)) }
        guard rate > 0, dataBytes > 0 else { return nil }
        return Double(dataBytes / 2) / Double(rate)
    }
}

extension DeviceAudio: LocalTakeFiles {
    public func importTake(from url: URL, window: RecordingWindow) async throws {
        freshRecordingForReview = false
        cancel()
        let ticket = generation
        let validated = try await LocalTakeImport.read(url, window: window)
        try Task.checkCancellation()
        guard ticket == generation else { throw CancellationError() }
        completedTake = .imported(validated)
        completedDuration = Self.waveDuration(validated)
    }
    public func exportLocalTake() throws -> Data {
        guard let bytes = completedTake?.localSpeechBytes else { throw PracticeError.unavailable }
        return bytes
    }
}

extension DeviceAudio: ReviewTakeSource {
    public func takeForApprovedReview() throws -> Data {
        guard freshRecordingForReview, capture == nil, player == nil, let lastGood else { throw AIFailure(.audio) }
        return lastGood
    }
}
#endif
