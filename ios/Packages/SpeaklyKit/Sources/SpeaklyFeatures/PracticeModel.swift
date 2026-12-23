import Foundation
import Observation
import SpeaklyCore

/// The Today word control only plays the chosen word; it never scores or uploads it.
@MainActor
public protocol PracticeWordAudio: AnyObject {
    var recorder: any PracticeAudio { get }
    func play(word: String, pace: SamplePace) async throws
    func stop()
}

@Observable @MainActor
public final class PracticeModel {
    public enum Mode: Equatable {
        case idle, sample, requesting, recording, processing, replay
    }

    public private(set) var practice: Practice?
    public private(set) var mode = Mode.idle
    public private(set) var playingWordIndex: Int?
    public var wordPlaybackAvailable: Bool { wordAudio != nil }
    public private(set) var hasTake = false
    public private(set) var importedTake = false
    /// Trying to replace a recording revokes its prior cloud eligibility, even
    /// if decoding fails. Local listening, draft editing and export remain intact.
    public private(set) var onlineReviewEligible = false
    public private(set) var importFailed = false
    public var supportsTakeFiles: Bool { audio is any LocalTakeFiles && !window.isRetell }
    public func importLocalTake(_ url: URL) {
        guard mode == .idle, practice != nil, let files = audio as? any LocalTakeFiles, !window.isRetell else { return }
        importFailed = false
        onlineReviewEligible = false
        perform(.processing) { model in
            do { try await files.importTake(from: url, window: model.window) }
            catch is CancellationError { throw CancellationError() }
            catch { model.importFailed = true; return }
            try Task.checkCancellation()
            model.localFeedback.newTake()
            model.acceptValidTake(imported: true)
        }
    }
    public func takeForLocalScoring() throws -> Data {
        guard mode == .idle, shareableTakeID != nil, !window.isRetell,
              let source = audio as? any LocalScoringSource else { throw PracticeError.unavailable }
        return try source.localScoringWave()
    }

    public func exportLocalTake() throws -> Data {
        guard mode == .idle, hasTake, let files = audio as? any LocalTakeFiles else { throw PracticeError.unavailable }
        return try files.exportLocalTake()
    }

    /// A failed retry may leave the earlier local take playable. Only the
    /// most recent *attempt*, if successfully completed, can be sent.
    public private(set) var shareableTakeID: UUID?
    public private(set) var problem: PracticeError?
    /// A call or a headset ended the last recording, and what was said until then is the current take.
    public private(set) var keptInterruptedTake = false
    public private(set) var storageWarning = false
    public private(set) var seconds = 0
    /// Live microphone level, 0...1. Read it only in the small view that draws it.
    public private(set) var inputLevel: Float = 0
    public private(set) var takeDurationSeconds: Double?
    /// The on-device sound scorer accepts at most 30 seconds.
    public var canScoreLocally: Bool { takeDurationSeconds.map { $0 <= 30 } ?? true }
    public private(set) var stoppedAtLimit = false
    public private(set) var loaded = false
    public private(set) var recordedCount = 0
    /// Distinct sentences recorded since this lesson was opened or restarted.
    public private(set) var recordedLines: Set<String> = []
    /// Counts valid practice turns, not each replacement recording of the same prompt.
    /// The audio and its transcript never enter the progress store.
    public private(set) var completedTurnCount = 0
    private var countedCurrentTurn = false
    /// Capture the sentence when audio finishes, not when a view later reads its count.
    public private(set) var lastRecordedPromptID: String?
    var recordingSource: any PracticeAudio { audio }
    #if DEBUG && targetEnvironment(simulator)
    private(set) var lastPersistedPosition: Position?
    #endif

    @ObservationIgnored private let onCompletedTurn: (@MainActor (String) -> Void)?
    @ObservationIgnored private let store: any LessonRepository
    @ObservationIgnored private let audio: any PracticeAudio
    @ObservationIgnored private let wordAudio: (any PracticeWordAudio)?
    @ObservationIgnored private var action: Task<Void, Never>?
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var token: UInt64 = 0

    // Ephemeral: shared by the replay control and the local editor for this model only.
    let localFeedback = LocalTakeFeedback()
    private let window: RecordingWindow
    public var maxRecordingSeconds: Int { window.rawValue }

    public init(store: any LessonRepository, audio: any PracticeAudio, window: RecordingWindow = .sentence,
                wordAudio: (any PracticeWordAudio)? = nil, onCompletedTurn: (@MainActor (String) -> Void)? = nil) {
        self.onCompletedTurn = onCompletedTurn
        self.window = window
        self.store = store
        self.audio = audio
        self.wordAudio = wordAudio
        audio.onInterruption = { [weak self] in self?.deviceInterrupted() }
        wordAudio?.recorder.onInterruption = { [weak self] in
            guard self?.playingWordIndex != nil else { return }
            self?.interrupt()
        }
    }

    public func load() async {
        guard !loaded else { return }
        loaded = true
        do {
            let lesson = try await store.load()
            let restored: Position?
            do {
                restored = try await store.restore()
            } catch {
                storageWarning = true
                restored = nil
            }
            practice = Practice(lesson: lesson, saved: restored)
            #if DEBUG && targetEnvironment(simulator)
            lastPersistedPosition = restored
            #endif
        } catch {
            problem = .content
        }
    }

    private func save() {
        guard let position = practice?.position else { return }
        let before = saving
        let service = store
        saving = Task { [weak self] in
            await before?.value
            do {
                try await service.save(position)
                #if DEBUG && targetEnvironment(simulator)
                self?.lastPersistedPosition = position
                #endif
                self?.storageWarning = false
            } catch {
                self?.storageWarning = true
            }
        }
    }

    /// Something outside the learner's control ended the audio: say so.
    public func interrupt() {
        if halt() { problem = .interrupted }
    }

    /// The device closed the microphone or the speaker. Words already spoken are still in the
    /// recorder's memory, so finish that take instead of dropping it.
    private func deviceInterrupted() {
        switch mode {
        case .recording: endRecording(interrupted: true)
        case .processing: break  // The take is already being kept.
        default: interrupt()
        }
    }

    /// The learner pressed Stop. That is not an error.
    public func stopPlayback() {
        guard mode == .sample || mode == .replay else { return }
        _ = halt()
    }

    /// Leaving the screen or the app. Keep what was already said instead of dropping the take.
    public func suspend() {
        if mode == .recording { stop() }
        // A take that is being finished is about to be kept; let it complete.
        else if mode != .processing { _ = halt() }
    }

    private func halt() -> Bool {
        localFeedback.cancel()
        let wasActive = mode != .idle
        token &+= 1
        action?.cancel()
        action = nil
        if playingWordIndex != nil { wordAudio?.stop() }
        playingWordIndex = nil
        inputLevel = 0
        audio.cancel()
        mode = .idle
        return wasActive
    }

    /// One serial writer owns the version-1 position even when the topic changes.
    @discardableResult public func openLesson(_ lesson: Lesson, index: Int) -> Bool {
        guard practice != nil, mode == .idle, lesson.lines.indices.contains(index) else { return false }
        // Reopening the finished last sentence must leave the completion screen.
        if practice?.lesson.id == lesson.id, practice?.index == index, practice?.step != .complete { return true }
        clearForNavigation()
        if practice?.lesson.id != lesson.id { recordedLines.removeAll() }
        practice = Practice(lesson: lesson,
                            saved: Position(lessonID: lesson.id, lineID: lesson.lines[index].id, step: .listen))
        save()
        return true
    }

    public func navigate(back: Bool) {
        guard mode == .idle else { return }
        if practice?.step == .complete { recordedLines.removeAll() }  // Restarting the lesson.
        clearForNavigation()
        if back { practice?.previous() } else { practice?.next() }
        save()
    }

    private func clearForNavigation() {
        localFeedback.resetPrompt()
        token &+= 1
        countedCurrentTurn = false
        importedTake = false
        onlineReviewEligible = false
        importFailed = false
        audio.clear()
        hasTake = false
        takeDurationSeconds = nil
        inputLevel = 0
        shareableTakeID = nil
        stoppedAtLimit = false
        problem = nil
        keptInterruptedTake = false
    }

    public func play(own: Bool, pace: SamplePace = .normal) {
        guard mode == .idle, let prompt = practice?.current,
              !own || hasTake else { return }
        perform(own ? .replay : .sample) { model in
            if own {
                try await model.audio.replay()
                try Task.checkCancellation()
                model.practice?.replayed()
            } else {
                try await model.audio.playSample(prompt.audio, pace: pace)
                try Task.checkCancellation()
                model.practice?.heardSample()
            }
            model.save()
        }
    }

    /// Single-word device playback is not completion of the sentence sample.
    /// Accept only a word in the currently shown prompt, with the same busy gate as the mic.
    public func playWord(at index: Int, pace: SamplePace = .normal) {
        guard mode == .idle, let wordAudio, let practice, practice.step != .complete else { return }
        let words = PracticeWordToken.inSentence(practice.current.english)
        guard words.indices.contains(index), let text = words[index].spoken else { return }
        // Match the web's single-word playback: allow slower speeds, never faster than normal.
        let wordPace: SamplePace = pace == .brisk ? .normal : pace
        playingWordIndex = index
        perform(.sample) { _ in
            try await wordAudio.play(word: text, pace: wordPace)
            try Task.checkCancellation()
        }
    }

    public func localTranscript(requestPermission: Bool = true) async throws -> String {
        guard mode == .idle, hasTake, let take = shareableTakeID, let id = practice?.current.id else {
            throw LocalTranscriptError.noResult
        }
        let ticket = token
        let value = try await audio.localTranscript(requestPermission: requestPermission)
        try Task.checkCancellation()
        guard token == ticket, mode == .idle, shareableTakeID == take, practice?.current.id == id else {
            throw CancellationError()
        }
        return value
    }

    public func record() {
        guard mode == .idle, practice != nil else { return }
        localFeedback.newTake()
        onlineReviewEligible = false
        shareableTakeID = nil
        perform(.requesting) { model in
            try await model.audio.begin(window: model.window)
            try Task.checkCancellation()
            model.seconds = 0
            model.inputLevel = 0
            model.stoppedAtLimit = false
            model.mode = .recording
            let clock = ContinuousClock()
            let start = clock.now
            while model.seconds < model.maxRecordingSeconds && !model.audio.reachedLimit {
                try await Task.sleep(for: .milliseconds(80))
                model.inputLevel = model.audio.inputLevel
                // Assign only real changes: the page reads seconds, and must not redraw with the meter.
                let elapsed = min(model.maxRecordingSeconds, Int((clock.now - start).components.seconds))
                if elapsed != model.seconds { model.seconds = elapsed }
            }
            model.inputLevel = 0
            model.stoppedAtLimit = true
            try await model.completeTake()
        }
    }

    public func stop() {
        guard mode == .recording else { return }
        endRecording(interrupted: false)
    }

    private func endRecording(interrupted: Bool) {
        // Replace the clock task without stopping the device input twice.
        action?.cancel()
        perform(.processing) { model in
            do { try await model.completeTake() } catch let issue {
                // Nothing usable was said before the call: that is the interruption's fault, not the learner's.
                throw interrupted && !(issue is CancellationError) ? PracticeError.interrupted as any Error : issue
            }
            if interrupted { model.keptInterruptedTake = true; model.problem = .interrupted }
        }
        // The screen may already be going away. Stay alive until the microphone is released.
        let finishing = action
        Task {
            await finishing?.value
            withExtendedLifetime(self) {}
        }
    }

    private func completeTake() async throws {
        mode = .processing
        inputLevel = 0
        try await audio.finish()
        try Task.checkCancellation()
        acceptValidTake(imported: false)
    }

    private func acceptValidTake(imported: Bool) {
        hasTake = audio.hasTake
        guard hasTake else { return }
        takeDurationSeconds = audio.takeDurationSeconds
        importedTake = imported
        onlineReviewEligible = !imported && !window.isRetell
        importFailed = false
        shareableTakeID = hasTake ? UUID() : nil
        practice?.recorded()
        if hasTake {
            lastRecordedPromptID = practice?.current.id
            if let id = practice?.current.id { recordedLines.insert(id) }
            recordedCount &+= 1
            completeSpeechTurn()
        }
        save()
    }

    /// A finalized Live response counts as speech without becoming a replayable or shareable file.
    public func completeSpeechTurn() {
        guard !countedCurrentTurn, let id = practice?.current.id else { return }
        countedCurrentTurn = true
        completedTurnCount &+= 1
        onCompletedTurn?(id)
    }

    private func perform(
        _ newMode: Mode,
        operation: @escaping @MainActor (PracticeModel) async throws -> Void
    ) {
        token &+= 1
        let ticket = token
        mode = newMode
        problem = nil
        keptInterruptedTake = false
        action = Task { [weak self] in
            guard let self, token == ticket else { return }
            do {
                try await operation(self)
            } catch {
                guard token == ticket else { return }
                audio.cancel()
                problem = (error as? PracticeError) ?? .unavailable
            }
            guard token == ticket else { return }
            playingWordIndex = nil
            inputLevel = 0
            mode = .idle
            action = nil
        }
    }
}
