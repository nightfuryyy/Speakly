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
    }

    private var lines = [String]()
    public init() {}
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
