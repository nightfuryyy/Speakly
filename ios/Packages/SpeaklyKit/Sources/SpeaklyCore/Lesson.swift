import Foundation

public struct Prompt: Decodable, Identifiable, Sendable {
    public let id: String
    public let english: String
    public let ipa: String
    public let vietnamese: String
    public let tipVI: String
    public let tipEN: String
    public let audio: String

    public var webSentenceID: String? { LearningCard.webSentenceID(for: id) }
}

public struct Lesson: Decodable, Identifiable, Sendable {
    public let id: String
    public let titleVI: String
    public let titleEN: String
    public let level: String
    public let lines: [Prompt]

    public static func decode(_ bytes: Data) throws -> Self {
        let value = try JSONDecoder().decode(Self.self, from: bytes)
        guard value.id == "topic:topic-0", value.lines.count == 8 else {
            throw PracticeError.content
        }
        for (offset, line) in value.lines.enumerated() {
            guard line.id == "\(value.id):\(offset)",
                  line.audio == line.id,
                  !line.english.isEmpty, !line.vietnamese.isEmpty, !line.ipa.isEmpty,
                  !line.tipEN.isEmpty, !line.tipVI.isEmpty else {
                throw PracticeError.content
            }
        }
        return value
    }
}

public enum Step: String, Codable, Sendable, Equatable {
    case listen, speak, replay, compare, complete
}

public struct Position: Codable, Equatable, Sendable {
    public let version: Int
    public let lessonID: String
    public let lineID: String
    public let step: Step

    public init(lessonID: String, lineID: String, step: Step) {
        self.version = 1
        self.lessonID = lessonID
        self.lineID = lineID
        self.step = step
    }
}

public struct Practice: Sendable {
    public let lesson: Lesson
    public private(set) var index: Int
    public private(set) var step: Step
    public var current: Prompt { lesson.lines[index] }
    public var position: Position {
        Position(lessonID: lesson.id, lineID: current.id, step: step)
    }

    public init(lesson: Lesson, saved: Position? = nil) {
        self.lesson = lesson
        if let saved, saved.version == 1, saved.lessonID == lesson.id,
           let found = lesson.lines.firstIndex(where: { $0.id == saved.lineID }) {
            index = found
            // No recording persists beyond this session. Never offer a dead play button.
            step = [.replay, .compare].contains(saved.step) ? .speak : saved.step
        } else {
            index = 0
            step = .listen
        }
    }

    public mutating func heardSample() {
        if step == .listen { step = .speak }
    }

    public mutating func recorded() { step = .replay }
    public mutating func replayed() { step = .compare }

    public mutating func previous() {
        if index > 0 { index -= 1 }
        step = .listen
    }

    public mutating func next() {
        if step == .complete {
            index = 0
            step = .listen
        } else if index + 1 < lesson.lines.count {
            index += 1
            step = .listen
        } else {
            step = .complete
        }
    }
}

public enum PracticeError: String, Error, Sendable {
    case microphoneDenied = "MIC_DENIED"
    case unavailable = "AUDIO_UNAVAILABLE"
    case interrupted = "AUDIO_INTERRUPTED"
    case silent = "SPEECH_NOT_DETECTED"
    case content = "LESSON_INVALID"
    case storage = "POSITION_UNAVAILABLE"
}

public protocol LessonRepository: Sendable {
    func load() async throws -> Lesson
    func restore() async throws -> Position?
    func save(_ position: Position) async throws
}

/// Fixed capture contracts. Retells use a separate, replay-only PCM buffer.
public enum RecordingWindow: Int, Sendable, CaseIterable {
    case sentence = 45
    case longAnswer = 90
    case retellGentle = 30
    case retellTwo = 120
    case retellThree = 180
    case retellFour = 240

    public var isRetell: Bool {
        switch self {
        case .sentence, .longAnswer: false
        case .retellGentle, .retellTwo, .retellThree, .retellFour: true
        }
    }

    public func frameLimit(sampleRate: Double) throws -> UInt32 {
        guard sampleRate.isFinite, (8_000...192_000).contains(sampleRate) else {
            throw PracticeError.unavailable
        }
        return UInt32(sampleRate.rounded()) * UInt32(rawValue)
    }
}

/// The web backup contract accepts exactly these four listening speeds.
public enum SamplePace: Double, Sendable, CaseIterable {
    case half = 0.5
    case relaxed = 0.75
    case normal = 1
    case brisk = 1.25

    public var label: String { self == .normal ? "1×" : "\(rawValue)×" }
}

@MainActor
public protocol PracticeAudio: AnyObject {
    var onInterruption: (@MainActor () -> Void)? { get set }
    var hasTake: Bool { get }
    var reachedLimit: Bool { get }
    var inputLevel: Float { get }
    var takeDurationSeconds: Double? { get }
    func localTranscript() async throws -> String
    /// Automatic retries must never open the operating system permission sheet.
    func localTranscript(requestPermission: Bool) async throws -> String
    func playSample(_ path: String) async throws
    func playSample(_ path: String, pace: SamplePace) async throws
    func replay() async throws
    func begin() async throws
    func begin(window: RecordingWindow) async throws
    func finish() async throws
    func cancel()
    func clear()
}
public extension PracticeAudio {
    var reachedLimit: Bool { false }
    var inputLevel: Float { 0 }
    var takeDurationSeconds: Double? { nil }
    func playSample(_ path: String, pace: SamplePace) async throws { try await playSample(path) }
    func begin(window: RecordingWindow) async throws { try await begin() }
    func localTranscript() async throws -> String { throw LocalTranscriptError.unavailable }
    func localTranscript(requestPermission: Bool) async throws -> String {
        guard requestPermission else { throw LocalTranscriptError.permission }
        return try await localTranscript()
    }
}

/// A picker grants access to exactly one file. No provider, remote service or backup sees these bytes.
@MainActor public protocol LocalTakeFiles: PracticeAudio {
    func importTake(from url: URL, window: RecordingWindow) async throws
    func exportLocalTake() throws -> Data
}

@MainActor public protocol LocalScoringSource: PracticeAudio {
    func localScoringWave() throws -> Data
}
