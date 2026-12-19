#if DEBUG && targetEnvironment(simulator) && !INSTALL_A
import Foundation
import SpeaklyCore
import SpeaklyFeatures

/// Only the simulator preflight may write a data-free marker. The CI process
/// chooses a fresh UUID and checks that this exact run loaded its first lesson.
enum SimulatorSmoke {
    static func ready() {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-uiTesting"), args.contains("-preflightSmoke"),
              let slot = args.firstIndex(of: "-fixtureRun"), slot + 1 < args.count,
              let run = UUID(uuidString: args[slot + 1]) else { return }
        let marker = FileManager.default.temporaryDirectory
            .appendingPathComponent("speakly-ready-\(run.uuidString)")
        try? Data("ready".utf8).write(to: marker, options: .atomic)
    }
}

@MainActor
final class TestAudio: PracticeAudio {
    var onInterruption: (@MainActor () -> Void)?
    private(set) var hasTake = false
    private let expectedWindow: RecordingWindow?

    init(expectedWindow: RecordingWindow? = nil) { self.expectedWindow = expectedWindow }

    func playSample(_ path: String) async throws { try await Task.sleep(for: .milliseconds(120)) }
    func replay() async throws { try await Task.sleep(for: .milliseconds(120)) }
    func begin() async throws {
        if ProcessInfo.processInfo.arguments.contains("-denyMic") {
            throw PracticeError.microphoneDenied
        }
    }
    func begin(window: RecordingWindow) async throws {
        if let expectedWindow, window != expectedWindow { throw PracticeError.unavailable }
        try await begin()
    }
    func localTranscript(requestPermission: Bool) async throws -> String {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-localSpeechDenied") { throw LocalTranscriptError.permission }
        guard hasTake, args.contains("-localSpeechFixture") else { throw LocalTranscriptError.unavailable }
        return "My own answer."
    }
    func finish() async throws { hasTake = true }
    func cancel() {}
    func clear() { hasTake = false }
}

/// Fixture-only word output for screenshots and the Today control test.
@MainActor
final class SimulatorTodayWordAudio: PracticeWordAudio {
    let recorder: any PracticeAudio = TestAudio()

    func play(word: String, pace: SamplePace) async throws {
        guard !word.isEmpty, pace != .brisk else { throw PracticeError.unavailable }
        try await Task.sleep(for: .seconds(3))
    }

    func stop() {}
}

/// The first sample fails. A second completed sample can unlock a response,
/// but no system audio session, Speech recognizer or mic is ever opened.
@MainActor
final class SimulatorPronunciationAudio: PronunciationAudio {
    let recorder: any PracticeAudio
    private var first = true

    private init(expectedWindow: RecordingWindow?) {
        recorder = TestAudio(expectedWindow: expectedWindow)
    }

    static func make(_ args: [String], expectedWindow: RecordingWindow? = nil) -> SimulatorPronunciationAudio? {
        guard args.contains("-uiTesting"), args.contains("-exerciseSpeech"),
              let slot = args.firstIndex(of: "-fixtureRun"), args.indices.contains(slot + 1),
              UUID(uuidString: args[slot + 1]) != nil else { return nil }
        return SimulatorPronunciationAudio(expectedWindow: expectedWindow)
    }

    func play(_ sample: PronunciationSample, slow: Bool) async throws {
        try Task.checkCancellation()
        guard !sample.text.isEmpty else { throw PracticeError.unavailable }
        try await Task.sleep(for: .milliseconds(100))
        if first {
            first = false
            throw PracticeError.unavailable
        }
    }

    func stop() {}
}

/// Only the recording-specific UI tests receive this capability. No system mic,
/// speech recognition, saved user take or real provider is ever involved.
@MainActor
final class SimulatorRecordingAudio: ReviewTakeSource {
    var onInterruption: (@MainActor () -> Void)?
    private(set) var hasTake = false
    private let rejectSecond: Bool
    private var attempt = 0
    private var activeAttempt: Int?
    private var lastTake: Data?

    private init(rejectSecond: Bool) {
        self.rejectSecond = rejectSecond
    }

    static func make(arguments: [String]) -> (any PracticeAudio)? {
        guard arguments.contains("-uiTesting"), arguments.contains("-mockRecording"),
              let offset = arguments.firstIndex(of: "-fixtureRun"), arguments.indices.contains(offset + 1),
              UUID(uuidString: arguments[offset + 1]) != nil else { return nil }
        return SimulatorRecordingAudio(rejectSecond: arguments.contains("-mockRecordingRejectSecond"))
    }

    func playSample(_ path: String) async throws { try await Task.sleep(for: .milliseconds(100)) }

    func replay() async throws {
        guard lastTake != nil else { throw PracticeError.unavailable }
        try await Task.sleep(for: .milliseconds(140))
    }

    func localTranscript() async throws -> String {
        guard hasTake else { throw LocalTranscriptError.noResult }
        try Task.checkCancellation()
        return "One offline fixture word."
    }
    func localTranscript(requestPermission: Bool) async throws -> String { try await localTranscript() }

    func begin() async throws {
        guard attempt < 8 else { throw PracticeError.unavailable }
        attempt += 1
        activeAttempt = attempt
    }

    func finish() async throws {
        guard let used = activeAttempt else { throw PracticeError.unavailable }
        activeAttempt = nil
        if rejectSecond && used == 2 { throw PracticeError.silent }
        try Task.checkCancellation()
        lastTake = Self.wave(for: used)
        hasTake = true
    }

    func cancel() { activeAttempt = nil }
    func clear() { cancel(); lastTake = nil; hasTake = false }

    func takeForApprovedReview() throws -> Data {
        guard let lastTake else { throw PracticeError.unavailable }
        return lastTake
    }

    /// Audible-format deterministic PCM (not played and contains no speech).
    /// The first sample identifies the attempt, so tests verify the exact take.
    private static func wave(for attempt: Int) -> Data {
        let frames = UInt32(4_000)
        var data = Data(capacity: 44 + Int(frames) * 2)
        func append<T: FixedWidthInteger>(_ n: T) {
            var bytes = n.littleEndian
            withUnsafeBytes(of: &bytes) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: "RIFF".utf8)
        append(frames * 2 + 36)
        data.append(contentsOf: "WAVEfmt ".utf8)
        append(UInt32(16))
        append(UInt16(1))
        append(UInt16(1))
        append(UInt32(16_000))
        append(UInt32(32_000))
        append(UInt16(2))
        append(UInt16(16))
        data.append(contentsOf: "data".utf8)
        append(frames * 2)
        let level = Int16(1_000 + 256 * attempt)
        for i in 0..<Int(frames) { append((i / 20).isMultiple(of: 2) ? level : -level) }
        return data
    }
}
#endif
