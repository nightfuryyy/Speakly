import Foundation
import SpeaklyCore

public actor LearningFileStore: LearningStore {
    private let content: URL
    private let file: URL
    private var cached: LearningCatalog?
    private let transferStore: ReviewSnapshotStore?
    private let onSharedWrite: (@MainActor @Sendable () -> Void)?
    private var baseline: (local: LearningProgress, groups: WebStudyBackup)?

    public init(content: URL, directory: URL, transferStore: ReviewSnapshotStore? = nil,
                onSharedWrite: (@MainActor @Sendable () -> Void)? = nil) {
        self.transferStore = transferStore
        self.onSharedWrite = onSharedWrite
        self.content = content.appendingPathComponent("library.json")
        self.file = directory.appendingPathComponent("speakly-learning-progress-v1.json")
    }

    public func catalog() throws -> LearningCatalog {
        if let cached { return cached }
        let value = try LearningCatalog.decode(Data(contentsOf: content, options: .mappedIfSafe))
        cached = value
        return value
    }

    private func localProgress() throws -> LearningProgress {
        do {
            let data = try Data(contentsOf: file)
            guard data.count <= 512 * 1024 else { throw PracticeError.storage }
            let value = try JSONDecoder().decode(LearningProgress.self, from: data)
            guard value.version == 1 else { throw PracticeError.storage }
            return value
        } catch CocoaError.fileReadNoSuchFile {
            return LearningProgress()
        }
    }

    public func progress() async throws -> LearningProgress {
        let local = try localProgress()
        guard let transferStore else { return local }
        let library = try catalog()
        let snapshot = try await transferStore.read()
        var groups = snapshot.study.selecting(LearningBackup.groups)
        var migrated = false
        // Upgrade existing native installs once, without replacing any restored
        // web group. An untouched install does not manufacture progress.
        if !snapshot.recoveredPrevious {
            let missing = LearningBackup.groups.subtracting(groups.includedGroups)
            if !missing.isEmpty {
                let migration = try LearningBackup.changes(from: LearningProgress(), to: local,
                                                           in: WebStudyBackup(), catalog: library).selecting(missing)
                if !migration.includedGroups.isEmpty {
                    groups = try await transferStore.updateLearning(migration, expecting: groups)
                    migrated = true
                }
            }
        }
        let state = try LearningBackup.restoring(groups, to: local, catalog: library)
        baseline = (state, groups)
        if migrated { await onSharedWrite?() }
        return state
    }

    public func nextRoutineDay() async throws -> String? {
        var snapshot = try localProgress()
        if let transferStore {
            let study = try await transferStore.read().study
            snapshot = try LearningBackup.restoring(study, to: snapshot, catalog: catalog())
        }
        guard !snapshot.reviewDates.isEmpty else { return nil }
        return try snapshot.nextRoutineDay(in: catalog())
    }

    public func save(_ state: LearningProgress) async throws {
        let data = try JSONEncoder().encode(state)
        guard data.count <= 512 * 1024 else { throw PracticeError.storage }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
                                                withIntermediateDirectories: true)
        var notify = false
        if let transferStore {
            if baseline == nil { _ = try await progress() }
            guard let prior = baseline else { throw ReviewDataError.unreadableSnapshot }
            let changed = try LearningBackup.changes(from: prior.local, to: state, in: prior.groups, catalog: catalog())
            let published = try await transferStore.updateLearning(changed, expecting: prior.groups)
            baseline = (state, published)
            notify = !changed.includedGroups.isEmpty
        }
        // A canonical group change invalidates a review page's CAS revision,
        // even if its independent local preferences fail to save. Do not replay
        // grades against a newer page; let the existing model open it afresh.
        do {
            #if os(iOS)
            try data.write(to: file, options: [.atomic, .completeFileProtection])
            #else
            try data.write(to: file, options: .atomic)
            #endif
        } catch {
            if notify { await onSharedWrite?() }
            throw error
        }
        if notify { await onSharedWrite?() }
    }
}

#if os(iOS)
import AVFoundation

// This adapter never accepts a URL or TTS text from a typed reply. The only
// samples are local catalog or in-memory exercise text.
// Avoid third-party and personal/novelty voices for user-created drafts.
@MainActor
public final class LearningAudio: NSObject, PracticeAudio, AVSpeechSynthesizerDelegate {
    private let card: LearningCard
    private let device: any PracticeAudio
    private let online: (any SampleVoiceClient)?
    private var clip: AVAudioPlayer?
    private var clipEnd: DevicePlaybackEnd?
    private var generation: UInt64 = 0
    private var fetching = false
    private let synth = AVSpeechSynthesizer()
    private let session = AVAudioSession.sharedInstance()
    private var speaking: AVSpeechUtterance?
    private var waiting: CheckedContinuation<Void, any Error>?
    private var watchdog: Task<Void, Never>?
    public var onInterruption: (@MainActor () -> Void)?
    public var hasTake: Bool { device.hasTake }
    public var reachedLimit: Bool { device.reachedLimit }
    public var inputLevel: Float { device.inputLevel }
    public var takeDurationSeconds: Double? { device.takeDurationSeconds }

    /// Use an explicitly selected AI voice first, then the bundled recording, Micro Voca and system speech. A learner's own text always stays on the device.
    public init(card: LearningCard, device: any PracticeAudio, online: (any SampleVoiceClient)? = nil) {
        self.card = card
        self.online = card.isDraft ? nil : online
        self.device = device
        super.init()
        synth.delegate = self
        device.onInterruption = { [weak self] in self?.onInterruption?() }
        NotificationCenter.default.addObserver(self, selector: #selector(interruption(_:)),
            name: AVAudioSession.interruptionNotification, object: session)
        NotificationCenter.default.addObserver(self, selector: #selector(reset(_:)),
            name: AVAudioSession.mediaServicesWereResetNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(route(_:)),
            name: AVAudioSession.routeChangeNotification, object: session)
    }

    @objc nonisolated private func interruption(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
        Task { @MainActor [weak self] in self?.interruptedSpeech() }
    }

    @objc nonisolated private func reset(_ notification: Notification) {
        Task { @MainActor [weak self] in self?.interruptedSpeech() }
    }

    @objc nonisolated private func route(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
              // Not .routeConfigurationChange: a Bluetooth headset switching profiles is not a device change.
              [.oldDeviceUnavailable, .newDeviceAvailable, .noSuitableRouteForCategory].contains(reason)
        else { return }
        Task { @MainActor [weak self] in self?.interruptedSpeech() }
    }

    private func interruptedSpeech() {
        guard speaking != nil || clip != nil || fetching else { return }
        cancel()
        onInterruption?()
    }

    public func playSample(_ id: String) async throws {
        try await playSample(id, pace: .normal)
    }

    public func playSample(_ id: String, pace: SamplePace) async throws {
        guard id == card.id, waiting == nil else { throw PracticeError.content }
        try Task.checkCancellation()
        generation &+= 1
        let ticket = generation
        stopClip()
        fetching = true
        defer { if ticket == generation { fetching = false } }
        if let bytes = try? await online?.sampleAudio(card.text) {
            try Task.checkCancellation()
            guard ticket == generation else { throw CancellationError() }
            if let audio = try? AVAudioPlayer(data: bytes) {
                fetching = false
                return try await play(audio, pace: pace, ticket: ticket)
            }
        }
        try Task.checkCancellation()
        guard ticket == generation else { throw CancellationError() }
        if let audio = await SampleAudio.bundled.preferredPlayer(card.text) {
            try Task.checkCancellation()
            guard ticket == generation else { throw CancellationError() }
            fetching = false
            return try await play(audio, pace: pace, ticket: ticket)
        }
        try Task.checkCancellation()
        guard ticket == generation else { throw CancellationError() }
        fetching = false
        guard let voice = DeviceVoices.sample() else {
            throw PracticeError.unavailable
        }
        try Task.checkCancellation()
        let utterance = AVSpeechUtterance(string: card.text)
        utterance.voice = voice
        utterance.rate = min(AVSpeechUtteranceMaximumSpeechRate,
                             max(AVSpeechUtteranceMinimumSpeechRate,
                                 AVSpeechUtteranceDefaultSpeechRate * Float(pace.rawValue)))
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        speaking = utterance
        let key = ObjectIdentifier(utterance)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                waiting = continuation
                synth.speak(utterance)
                watchdog = Task { @MainActor [weak self] in
                    do { try await Task.sleep(for: .seconds(180.0 / pace.rawValue)) } catch { return }
                    self?.finishSpeech(key, error: PracticeError.unavailable)
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.finishSpeech(key, error: CancellationError()) }
        }
    }

    private func play(_ audio: AVAudioPlayer, pace: SamplePace, ticket: UInt64) async throws {
        let end = DevicePlaybackEnd()
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        audio.enableRate = true
        audio.rate = Float(pace.rawValue)
        clip = audio
        clipEnd = end
        defer { if ticket == generation { stopClip() } }
        try await end.play(audio)
        try Task.checkCancellation()
        guard ticket == generation else { throw CancellationError() }
    }

    private func stopClip() {
        clipEnd?.cancel()
        clipEnd = nil
        guard let clip else { return }
        clip.stop()
        self.clip = nil
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                              didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in self?.finishSpeech(id, error: nil) }
    }

    nonisolated public func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer,
                                              didCancel utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in self?.finishSpeech(id, error: PracticeError.interrupted) }
    }

    private func finishSpeech(_ key: ObjectIdentifier, error: (any Error)?) {
        guard let current = speaking, ObjectIdentifier(current) == key, let pending = waiting else { return }
        waiting = nil
        speaking = nil
        watchdog?.cancel()
        watchdog = nil
        if error != nil { synth.stopSpeaking(at: .immediate) }
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        if let error { pending.resume(throwing: error) } else { pending.resume() }
    }

    public func cancel() {
        generation &+= 1
        fetching = false
        stopClip()
        if let current = speaking { finishSpeech(ObjectIdentifier(current), error: CancellationError()) }
        device.cancel()
    }

    public func clear() { cancel(); device.clear() }
    public func begin() async throws { try await device.begin() }
    public func begin(window: RecordingWindow) async throws { try await device.begin(window: window) }
    public func finish() async throws { try await device.finish() }
    public func replay() async throws { try await device.replay() }
    public func localTranscript() async throws -> String { try await device.localTranscript() }
    public func localTranscript(requestPermission: Bool) async throws -> String {
        try await device.localTranscript(requestPermission: requestPermission)
    }
}

extension LearningAudio: ReviewTakeSource {
    public func takeForApprovedReview() throws -> Data {
        guard let source = device as? any ReviewTakeSource else { throw AIFailure(.audio) }
        return try source.takeForApprovedReview()
    }
}
#endif

#if os(iOS)
extension LearningAudio: LocalScoringSource {
    public func localScoringWave() throws -> Data {
        guard let source = device as? any LocalTakeFiles else { throw PracticeError.unavailable }
        return try source.exportLocalTake()
    }
}
#endif
