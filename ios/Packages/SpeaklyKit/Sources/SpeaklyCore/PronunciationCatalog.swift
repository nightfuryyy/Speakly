import Foundation

/// Frozen v60 public teaching content. No profile, credentials or learner audio.
public struct PronunciationCatalog: Decodable, Sendable {
    private enum CodingKeys: String, CodingKey { case schema, source, notice, pairs, guides, words, reading, drills }
    public private(set) var downloadedIDs = Set<String>()

    public func preferringPublic(_ downloads: [PublicCurriculum]) -> Self {
        var result = self
        for row in downloads.flatMap(\.pronunciationRows) {
            switch row {
            case let .guide(sound, guide):
                guard guides[sound]?.id == guide.id else { continue }
                result.guides[sound] = guide
                result.downloadedIDs.insert(guide.id)
            case let .word(word):
                guard let index = words.firstIndex(where: { $0.id == word.id }) else { continue }
                result.words[index] = word
                result.downloadedIDs.insert(word.id)
            case let .drill(drill):
                guard let index = drills.firstIndex(where: { $0.id == drill.id && $0.mode == drill.mode }) else { continue }
                result.drills[index] = drill
                result.downloadedIDs.insert(drill.id)
            }
        }
        return result
    }

    public let schema: Int
    public let source: String
    public let notice: String
    public let pairs: [Contrast]
    public private(set) var guides: [String: Guide]
    public private(set) var words: [Trap]
    public let reading: ReadingGuide
    public private(set) var drills: [Drill]

    public struct Contrast: Decodable, Identifiable, Sendable {
        public let id, group: String
        public let phones: [String]
        public let rounds: [Round]
    }

    public struct Round: Decodable, Identifiable, Sendable {
        public let id, before, after: String
        public let words: [String]
        public let clips: [String]?
    }

    public struct Guide: Decodable, Sendable {
        public let id, word, phrase, sentence, phraseVi, sentenceVi: String
        public let clip: String?
        public let voiced: Bool
        public let vi, en: Coaching
    }

    public struct Coaching: Decodable, Sendable {
        public let name, mouth, tongue, air, cue, mistake, check, bridge: String
    }

    public struct Trap: Decodable, Identifiable, Sendable {
        public let id, word, group, phrase, sentence, ipa, source: String
        public let syllables: [String]
        public let stress: Int
        public let workplace: Bool
        public let vi, en: Explanation
        public let clips: [String: String]
        public let evidence: Evidence

        public var nounContext: Bool {
            ["record", "contract", "present", "increase", "export"].contains(word)
        }

        public func sample(_ part: PhrasePart) -> PronunciationSample {
            // The isolated spelling can trigger verb stress. Use the noun phrase instead.
            let kind: PhrasePart = part == .word && nounContext ? .phrase : part
            return PronunciationSample(text: text(kind), clip: clips[kind.rawValue])
        }

        public func text(_ part: PhrasePart) -> String {
            switch part {
            case .word: word
            case .phrase: phrase
            case .sentence: sentence
            }
        }
    }

    public struct Evidence: Decodable, Sendable {
        public let type, url, noteVi, noteEn: String
    }

    public struct Explanation: Decodable, Sendable {
        public let meaning, trap, fix, check: String
        public let phrase, sentence, note: String?
        public let reading: Cue?
    }

    public struct Cue: Decodable, Sendable {
        public let wrong, closer: String
    }

    public struct ReadingGuide: Decodable, Sendable {
        public let vi, en: [String]
    }

    public struct Drill: Decodable, Identifiable, Sendable {
        public let id, mode, level, phrase: String
        public let word, ipa, feature, focusText, focusClip, clip, source: String?
        public let vi, en: PromptInfo
        public let tokens: [String]
        public let hints, marked: [Int]
        public let join: Int?
        public let answer: Int
        public let options: [Option]

        /// The sentence and its audio retain their punctuation. A cue quotes
        /// just the target word, so "card?" does not become "card?.".
        public func revealedAnnotation(english: Bool) -> String? {
            let sentenceMarks = CharacterSet(charactersIn: ".,?!:;…“”\"()[]")
            func word(_ index: Int) -> String? {
                guard tokens.indices.contains(index) else { return nil }
                let result = tokens[index].trimmingCharacters(in: sentenceMarks)
                return result.isEmpty ? nil : result
            }
            if mode == "linking", let join, join > 0, let left = word(join - 1), let right = word(join) {
                return english ? "Link \(left) to \(right)." : "Nối \(left) với \(right)."
            }
            let words = tokens.indices.filter { marked.contains($0) }.compactMap(word).joined(separator: ", ")
            guard !words.isEmpty else { return nil }
            switch mode {
            case "stress", "rhythm": return english ? "Emphasis: \(words)." : "Nhấn vào: \(words)."
            case "endings": return english ? "Listen for the endings in: \(words)." : "Chú ý âm cuối ở: \(words)."
            case "linking": return english ? "Highlighted words: \(words)." : "Các từ cần nghe kỹ: \(words)."
            default: return nil
            }
        }

        public struct PromptInfo: Decodable, Sendable {
            public let meaning, drill: String?
            public let focus, explanation: String
        }

        public struct Option: Decodable, Identifiable, Sendable {
            public let value: Int
            public let vi, en: String
            public var id: Int { value }
        }
    }

    public static func decode(_ raw: Data) throws -> Self {
        guard raw.count <= 1_500_000 else { throw PracticeError.content }
        let value = try JSONDecoder().decode(Self.self, from: raw)
        guard value.schema == 1, value.source == "afe790a66aa61b02d1a8b12a451ece6d38711f66",
              value.pairs.count == 26, value.guides.count == 37, value.words.count == 130,
              value.drills.count == 142,
              Set(value.words.map(\.id)).count == value.words.count,
              Set(value.pairs.map(\.id)).count == value.pairs.count,
              Set(value.pairs.flatMap(\.rounds).map(\.id)).count == 78,
              Set(value.drills.map(\.id)).count == value.drills.count
        else { throw PracticeError.content }
        for pair in value.pairs {
            guard pair.phones.count == 2, pair.rounds.count == 3,
                  pair.phones.allSatisfy({ value.guides[$0] != nil }),
                  pair.rounds.allSatisfy({ $0.words.count == 2 && ($0.clips == nil || $0.clips?.count == 2) })
            else { throw PracticeError.content }
        }
        for word in value.words {
            guard word.id == "word:" + word.word.lowercased(), word.vi.reading != nil,
                  word.syllables.indices.contains(word.stress) else { throw PracticeError.content }
        }
        for (mode, count) in [("stress", 42), ("endings", 42), ("linking", 42), ("rhythm", 16)] {
            guard value.drills.filter({ $0.mode == mode }).count == count else { throw PracticeError.content }
        }
        for row in value.drills {
            guard row.options.count >= 2, Set(row.options.map(\.value)).count == row.options.count,
                  row.options.contains(where: { $0.value == row.answer }),
                  !row.tokens.isEmpty, row.tokens.joined(separator: " ") == row.phrase,
                  row.marked.allSatisfy({ row.tokens.indices.contains($0) }),
                  row.hints.allSatisfy({ row.tokens.indices.contains($0) })
            else { throw PracticeError.content }
        }
        return value
    }

    public func matchingWords(_ query: String, group: String) -> [Trap] {
        let needle = Self.fold(query)
        let parts = needle.split(separator: " ").map(String.init)
        var rows = words.filter { row in
            if group == "workplace" {
                if !row.workplace { return false }
            } else if !group.isEmpty && group != row.group {
                return false
            }
            if parts.isEmpty { return true }
            let text = Self.fold([row.word, row.vi.meaning, row.en.meaning].joined(separator: " "))
            return parts.allSatisfy { text.contains($0) }
        }
        if let index = rows.firstIndex(where: { Self.fold($0.word) == needle }), index > 0 {
            let match = rows.remove(at: index)
            rows.insert(match, at: 0)
        }
        return rows
    }

    private static func fold(_ text: String) -> String {
        let plain = text.folding(options: [.diacriticInsensitive, .caseInsensitive],
                                 locale: Locale(identifier: "vi_VN"))
            .lowercased().replacingOccurrences(of: "đ", with: "d")
        return plain.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: " ")
    }
}

public enum PhrasePart: String, CaseIterable, Sendable {
    case word, phrase, sentence
    public var limit: Int { self == .sentence ? 12 : 6 }
}

public struct PronunciationSample: Sendable, Equatable {
    public let text: String
    public let clip: String?
    public init(text: String, clip: String? = nil) {
        self.text = text
        self.clip = clip
    }
}

public protocol PronunciationLibrary: Sendable {
    func catalog() async throws -> PronunciationCatalog
}

public enum PronunciationSampleSource: Sendable, Equatable {
    case bundled, deviceUS, unspecified
}

@MainActor
public protocol PronunciationAudio: AnyObject {
    var recorder: any PracticeAudio { get }
    /// The legacy 0.82× slow example is kept for the Review and Advanced adapters.
    func play(_ sample: PronunciationSample, slow: Bool) async throws
    func play(_ sample: PronunciationSample, pace: SamplePace) async throws
    func source(for sample: PronunciationSample) -> PronunciationSampleSource
    func stop()
}

public extension PronunciationAudio {
    func play(_ sample: PronunciationSample, pace: SamplePace) async throws {
        try await play(sample, slow: pace.rawValue < 1)
    }

    func source(for sample: PronunciationSample) -> PronunciationSampleSource { .unspecified }
}
