import Foundation

/// Numeric scores and retry positions for the v60 public bank. The wire keys
/// are v60's JSON tuples with public resource IDs, not local paths to read.
public struct MediaDictationHistory: Equatable, Sendable {
    public struct Attempt: Codable, Equatable, Sendable {
        public let score: Int
        public let dialogue: Bool
    }

    public struct Retry: Equatable, Identifiable, Sendable {
        public let id: String
        public let wordIndexes: [Int]
    }

    public struct Submission: Sendable {
        let id: String
        let score: Int
        let exact: Bool
        let wordIndexes: [Int]
        fileprivate let hasAnswerWords: Bool

        /// Capture only numeric feedback. Never pass learner text to a write task.
        public init(id: String, result: MediaDictation) {
            self.id = id
            score = result.score
            hasAnswerWords = result.edits.contains { $0.actual != nil }
            var position = 0
            var indexes: [Int] = []
            var exact = true
            for edit in result.edits {
                if edit.kind != .correct { exact = false }
                if edit.kind == .extra { continue }
                if edit.kind != .correct { indexes.append(position) }
                position += 1
            }
            self.exact = exact
            wordIndexes = indexes
        }
    }

    private struct WireRetry: Codable {
        let key: String
        let wordIndexes: [Int]
    }

    public static let scoresGroup = "speakly-dictation"
    public static let mistakesGroup = "speakly-dictation-mistakes"
    public static let historyLimit = 20
    public static let mistakeLimit = 12
    private static let maximumWords = 256

    public private(set) var attempts: [Attempt] = []
    public private(set) var retries: [Retry] = []

    public init() {}

    private static let bundled: [String: String] = {
        // Exact v60 allowlist. Cross-checked against the generated catalog in tests.
        var keys: [String: String] = [:]
        func add(_ directory: String, _ stem: String, dialogue: Bool) {
            keys[directory + ":" + stem] = "[null,\(dialogue),\"/audio/\(directory)/\(stem).mp3\"]"
        }
        for clip in 0..<24 { add("dictation", String(clip), dialogue: true) }
        for film in 0..<2 {
            for line in 0..<7 { add("films", "\(film)-\(line)", dialogue: false) }
        }
        for (prefix, count) in [("sintel", 7), ("steel", 8), ("sprite", 8),
                                ("elephants", 13), ("cosmos", 18), ("sita", 10)] {
            for line in 1...count { add("modern", "\(prefix)-\(line)", dialogue: false) }
        }
        return keys
    }()
    private static let idForKey = Dictionary(uniqueKeysWithValues: bundled.map { ($0.value, $0.key) })

    /// Existing v60 backups may have remote clips, local files or scene keys.
    /// Only exact public keys can be stored by the native feature or exported by it.
    private static func normalized(_ rows: [WireRetry]) -> [Retry] {
        var results: [Retry] = []
        var seen = Set<String>()
        for row in rows {
            guard row.key.utf8.count <= 96, let id = idForKey[row.key],
                  seen.insert(id).inserted else { continue }
            let positions = row.wordIndexes.prefix(maximumWords).filter { (0..<maximumWords).contains($0) }
            results.append(Retry(id: id, wordIndexes: Set(positions).sorted()))
            if results.count == mistakeLimit { break }
        }
        return results
    }

    private static func counts(_ library: MediaLibrary) -> [String: Int] {
        var values: [String: Int] = [:]
        for item in library.dialogues { values[item.id] = item.lines.flatMap(MediaDictation.words).count }
        for cue in library.films.flatMap(\.cues) { values[cue.id] = MediaDictation.words(cue.text).count }
        return values
    }

    public init(_ source: WebStudyBackup, library: MediaLibrary) throws {
        attempts = Array((try source.group(Self.scoresGroup, as: [Attempt].self) ?? [])
            .prefix(Self.historyLimit))
        let rows = try source.group(Self.mistakesGroup, as: [WireRetry].self) ?? []
        let counts = Self.counts(library)
        retries = Self.normalized(rows).compactMap { item in
            guard let count = counts[item.id], count > 0 else { return nil }
            return Retry(id: item.id, wordIndexes: item.wordIndexes.filter { $0 < count })
        }
    }

    public var average: Int? {
        guard !attempts.isEmpty else { return nil }
        return Int((Double(attempts.reduce(0) { $0 + $1.score }) / Double(attempts.count)).rounded())
    }

    public mutating func record(_ submission: Submission, in library: MediaLibrary) throws {
        guard submission.hasAnswerWords, Self.bundled[submission.id] != nil, (0...100).contains(submission.score),
              let count = Self.counts(library)[submission.id], count > 0 else {
            throw PracticeError.content
        }
        attempts.insert(Attempt(score: submission.score, dialogue: submission.id.hasPrefix("dictation:")), at: 0)
        attempts = Array(attempts.prefix(Self.historyLimit))
        retries.removeAll { $0.id == submission.id }
        // Rounded scores of 100 can still contain a real mismatch. An
        // extra-only answer also goes back into the queue, with no bogus index.
        if !submission.exact {
            retries.insert(Retry(id: submission.id, wordIndexes: submission.wordIndexes.filter { $0 < count }), at: 0)
            retries = Array(retries.prefix(Self.mistakeLimit))
        }
    }

    private static func wire(_ retries: [Retry]) -> [WireRetry] {
        retries.compactMap { item in bundled[item.id].map { WireRetry(key: $0, wordIndexes: item.wordIndexes) } }
    }

    public func applying(to prior: WebStudyBackup) throws -> WebStudyBackup {
        var next = prior
        try next.setGroup(Self.scoresGroup, value: attempts)
        try next.setGroup(Self.mistakesGroup, value: Self.wire(retries))
        return next
    }

    /// Used for both directions of the opt-in backup UX. Unsupported-only
    /// mistake lists are omitted instead of clearing the recipient's queue.
    public static func transferProjection(_ source: WebStudyBackup) throws -> WebStudyBackup {
        var safe = source.selecting(Set(source.includedGroups).subtracting([scoresGroup, mistakesGroup]))
        if let raw = try source.group(scoresGroup, as: [Attempt].self) {
            try safe.setGroup(scoresGroup, value: Array(raw.prefix(historyLimit)))
        }
        if let raw = try source.group(mistakesGroup, as: [WireRetry].self) {
            let rows = normalized(raw)
            if !rows.isEmpty || raw.isEmpty {
                try safe.setGroup(mistakesGroup, value: wire(rows))
            }
        }
        return safe
    }
}

@MainActor
public protocol MediaDictationPersistence: AnyObject {
    func dictationHistory(library: MediaLibrary) async throws -> MediaDictationHistory
    func recordDictation(_ submission: MediaDictationHistory.Submission, library: MediaLibrary) async throws
        -> MediaDictationHistory
}
