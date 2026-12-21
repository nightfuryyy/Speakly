import Foundation

/// Deliberately closed: no error descriptions, URLs, response bodies or user
/// strings can be appended. Keep this session only, never in a study backup.
public struct SupportReport: Sendable {
    public enum Code: String, Sendable {
        case mic = "MIC_DENIED"
        case sound = "AUDIO_UNAVAILABLE"
        case interruption = "AUDIO_INTERRUPTED"
        case silent = "SPEECH_NOT_DETECTED"
        case lesson = "LESSON_INVALID"
        case position = "POSITION_UNAVAILABLE"
        case library = "REVIEW_STORAGE"
        case conflict = "REVIEW_CHANGED"
        case reminder = "REMINDER_UNAVAILABLE"
        case ai = "AI_REQUEST_FAILED"
        case aiNetwork = "AI_NETWORK_UNAVAILABLE"
        case live = "LIVE_STOPPED"
        case youtube = "YOUTUBE_UNAVAILABLE"
        case media = "MEDIA_IMPORT_FAILED"
        /// The previous run was still in the foreground when it ended: a crash, a
        /// watchdog or memory termination, or a forced quit. Not proof of a crash.
        case unclosed = "PREVIOUS_SESSION_NOT_CLOSED"
        /// iOS delivered a crash or hang report for an earlier run (MetricKit).
        case crash = "CRASH_REPORTED"
        case hang = "HANG_REPORTED"

        public init(_ error: PracticeError) {
            switch error {
            case .microphoneDenied: self = .mic
            case .unavailable: self = .sound
            case .interrupted: self = .interruption
            case .silent: self = .silent
            case .content: self = .lesson
            case .storage: self = .position
            }
        }

        public init(_ error: ReviewDataError) {
            self = error == .staleRevision ? .conflict : .library
        }

        public init(_ failure: AIFailure) {
            self = [.network, .timeout].contains(failure.kind) ? .aiNetwork : .ai
        }
    }

    private var lines = [String]()
    public init() {}

    /// Rebuild from a persisted history. Only well-formed `<ISO 8601> <known code>`
    /// lines survive, so a damaged or edited file can never add free text.
    public init(restoring text: String) {
        let parser = ISO8601DateFormatter()
        for line in text.split(separator: "\n").suffix(24) {
            let parts = line.split(separator: " ")
            guard parts.count == 2, let time = parser.date(from: String(parts[0])),
                  let code = Code(rawValue: String(parts[1])) else { continue }
            append(code, at: time)
        }
    }

    /// The persisted form; the same closed lines as the preview, without its header.
    public var history: String { lines.joined(separator: "\n") }
    public var isEmpty: Bool { lines.isEmpty }
    public mutating func clear() { lines.removeAll() }

    public mutating func append(_ code: Code, at time: Date = Date()) {
        let stamp = ISO8601DateFormatter().string(from: time)
        if lines.count >= 24 { lines.removeFirst() }
        lines.append(stamp + " " + code.rawValue)
    }

    public func preview(version: String, build: String, commit: String, system: String) -> String {
        func numeric(_ value: String) -> String {
            guard !value.isEmpty, value.utf8.count <= 20,
                  value.utf8.allSatisfy({ (48...57).contains($0) || $0 == 46 }) else { return "?" }
            return value
        }
        let sha = commit.utf8.count == 40 && commit.utf8.allSatisfy {
            (48...57).contains($0) || (97...102).contains($0)
        } ? String(commit.prefix(12)) : "?"
        let header = "Speakly \(numeric(version)) (\(numeric(build))) · \(sha) · iOS \(numeric(system))"
        return ([header] + lines).joined(separator: "\n")
    }
}

/// Process-wide sink for closed support codes, so services and features can record
/// an issue without depending on the app target. The history survives relaunches in
/// the app's private data folder. No messages, URLs, bodies or user text are accepted.
public final class SupportLog: @unchecked Sendable {
    public static let shared = SupportLog()
    public static let didChange = Notification.Name("SpeaklySupportLogDidChange")
    private static let historyName = "support-history.txt"
    private static let markerName = "session-open"

    private let lock = NSLock()
    private var report = SupportReport()
    private var folder: URL?

    public init() {}

    public var current: SupportReport { lock.withLock { report } }

    /// Call once at launch with the app's private data directory. Restores the
    /// history and records whether the previous run ended in the foreground.
    public func open(directory: URL) {
        let folder = directory.appendingPathComponent("Diagnostics", isDirectory: true)
        let manager = FileManager.default
        let unclosed: Bool = lock.withLock {
            self.folder = folder
            try? manager.createDirectory(at: folder, withIntermediateDirectories: true)
            if let text = try? String(contentsOf: folder.appendingPathComponent(Self.historyName), encoding: .utf8) {
                report = SupportReport(restoring: text)
            }
            return manager.fileExists(atPath: folder.appendingPathComponent(Self.markerName).path)
        }
        if unclosed { record(.unclosed) }
        sessionActive(true)
    }

    /// The marker exists only while the app is in the foreground. iOS may end a
    /// suspended app silently; only a foreground end leaves the marker behind.
    public func sessionActive(_ active: Bool) {
        lock.withLock {
            guard let folder else { return }
            let marker = folder.appendingPathComponent(Self.markerName)
            if active { Self.write(Data(), to: marker) } else { try? FileManager.default.removeItem(at: marker) }
        }
    }

    public func record(_ code: SupportReport.Code, at time: Date = Date()) {
        lock.withLock {
            report.append(code, at: time)
            persist()
        }
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }

    /// Cancellation is a user choice, not a problem worth reporting.
    public func record(_ failure: AIFailure) {
        guard failure.kind != .cancelled else { return }
        record(SupportReport.Code(failure))
    }

    public func clear() {
        lock.withLock {
            report.clear()
            persist()
        }
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }

    private func persist() {
        guard let folder else { return }
        Self.write(Data(report.history.utf8), to: folder.appendingPathComponent(Self.historyName))
    }

    private static func write(_ data: Data, to url: URL) {
        #if os(iOS)
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try? data.write(to: url, options: .atomic)
        #endif
    }
}
