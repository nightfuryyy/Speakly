import Foundation

public enum LearningKind: String, Codable, Sendable, CaseIterable {
    case topic, reply, reading, speaking, vocabulary, roleplay, routine
}

public struct LearningLabel: Decodable, Sendable {
    public let vi: String
    public let en: String
    public func title(english: Bool) -> String { english ? en : vi }
}

public struct LearningCard: Decodable, Identifiable, Sendable {
    public let id: String
    public let text: String
    public let vi: String?
    public let ipa: String?
    public struct TargetWord: Decodable, Sendable {
        public let word: String
        public let sounds: [String]
    }
    // A reference dictionary, never a measurement from the learner's recording.
    public var targetSounds: [TargetWord]? = nil
    public let tip: LearningLabel?
    public let level: String?
    public let phrase: String?
    public let meaning: String?
    public let gap: String?
    public let starter: String?
    public let answer: String?
    public let recall: String?
    public let goal: String?

    // src/content.js:sentenceKey uses "slot-line" for these bundled topics.
    public var webSentenceID: String? { Self.webSentenceID(for: id) }

    public static func webSentenceID(for promptID: String) -> String? {
        let fields = promptID.split(separator: ":")
        guard fields.count == 3, fields[0] == "topic", fields[1].hasPrefix("topic-"),
              let slot = Int(fields[1].dropFirst(6)), (0..<22).contains(slot),
              let line = Int(fields[2]), (0..<8).contains(line),
              promptID == "topic:topic-\(slot):\(line)" else { return nil }
        return "\(slot)-\(line)"
    }

    // No arbitrary filenames or URLs from the catalog. A reviewed café ID maps
    // to the same eight clips that the P1 integrity checker already validates.
    public var bundledClip: String? {
        for slot in 0..<8 where id == "topic:topic-0:\(slot)" {
            return "audio/cafe/0-\(slot).mp3"
        }
        return nil
    }

    // Keep parity with workVocabulary.sameExpression, including curly apostrophes.
    public func accepts(_ input: String) -> Bool {
        func normalize(_ value: String) -> String {
            let text = value.precomposedStringWithCompatibilityMapping.lowercased()
                .replacingOccurrences(of: "[‘’]", with: "'", options: .regularExpression)
                .replacingOccurrences(of: "[‐‑]", with: "-", options: .regularExpression)
                .split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
                .replacingOccurrences(of: "[.,!?]+$", with: "", options: .regularExpression)
            return text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let phrase, gap != nil, input.utf16.count <= 140 else { return false }
        let candidate = normalize(input)
        return !candidate.isEmpty && candidate == normalize(phrase)
    }
}

public struct LearningDeck: Decodable, Identifiable, Sendable {
    public let id: String
    public let kind: LearningKind
    public let title: LearningLabel
    public let level: String?
    public let goals: [String]
    public let cards: [LearningCard]
    public var studyCategory: String? = nil

    /// A multi-sentence lesson comes only from the validated bundled topic.
    public var speakingLesson: Lesson? {
        guard kind == .topic, let level, !level.isEmpty, cards.count == 8 else { return nil }
        var lines: [Prompt] = []
        for (index, card) in cards.enumerated() {
            guard card.id == "\(id):\(index)", card.webSentenceID != nil, let vi = card.vi, !vi.isEmpty,
                  let ipa = card.ipa, !ipa.isEmpty, let tip = card.tip,
                  !tip.vi.isEmpty, !tip.en.isEmpty else { return nil }
            lines.append(Prompt(id: card.id, english: card.text, ipa: ipa, vietnamese: vi,
                                tipVI: tip.vi, tipEN: tip.en, audio: card.bundledClip ?? card.id))
        }
        return Lesson(id: id, titleVI: title.vi, titleEN: title.en, level: level, lines: lines)
    }

    public var levelLabel: String? {
        switch level {
        case "B1": return "B1 · IELTS ≈4.0–5.0"
        case "B2": return "B2 · IELTS ≈5.5–6.5"
        default: return level
        }
    }
}

public struct LearningCatalog: Decodable, Sendable {
    public let schema: Int
    public let siteSHA: String
    public let decks: [LearningDeck]

    public static func decode(_ data: Data) throws -> Self {
        guard data.count <= 1_000_000 else { throw PracticeError.content }
        let catalog = try JSONDecoder().decode(Self.self, from: data)
        guard catalog.schema == 1, catalog.siteSHA == "afe790a66aa61b02d1a8b12a451ece6d38711f66",
              !catalog.decks.isEmpty, catalog.decks.count <= 500 else { throw PracticeError.content }
        var ids = Set<String>()
        for deck in catalog.decks {
            guard !deck.id.isEmpty, ids.insert(deck.id).inserted, !deck.cards.isEmpty,
                  !deck.title.vi.isEmpty, !deck.title.en.isEmpty,
                  deck.kind != .roleplay || deck.cards.count == 5,
                  deck.kind != .routine || deck.cards.count == 4 else { throw PracticeError.content }
            for card in deck.cards {
                guard !card.id.isEmpty, ids.insert(card.id).inserted, !card.text.isEmpty,
                      card.text.utf16.count <= 1_300,
                      deck.kind != .vocabulary || (card.gap != nil && card.phrase != nil) else {
                    throw PracticeError.content
                }
            }
        }
        return catalog
    }

    public func replyDeck(for topicID: String) -> LearningDeck? {
        guard decks.contains(where: { $0.kind == .topic && $0.id == topicID }) else { return nil }
        return decks.first { $0.kind == .reply && $0.id == "reply:" + topicID }
    }

    public func entryDeck(for kind: LearningKind, progress: LearningProgress, today: String, preferDue: Bool = false) -> LearningDeck? {
        let matches = decks.filter { $0.kind == kind && !$0.cards.isEmpty }
        if kind == .routine, preferDue,
           let due = matches.filter({ progress.due($0, today: today) }).min(by: {
               (progress.reviewDates[$0.id] ?? "", $0.id) < (progress.reviewDates[$1.id] ?? "", $1.id)
           }) { return due }
        if kind == .routine, let active = matches.first(where: {
            $0.id == progress.activeRoutine && progress.cursor[$0.id] != nil
        }) { return active }
        if kind == .reading, let recent = matches.first(where: { $0.id == progress.lastReading }) { return recent }
        if let last = matches.first(where: { $0.id == progress.lastDeck && progress.cursor[$0.id] != nil }) {
            return last
        }
        if kind == .routine, let due = matches.filter({ progress.due($0, today: today) })
            .min(by: { (progress.reviewDates[$0.id] ?? "") < (progress.reviewDates[$1.id] ?? "") }) {
            return due
        }
        return matches.first(where: { progress.cursor[$0.id] != nil }) ?? matches.first
    }

    public func matching(_ kind: LearningKind, goal: String = "", level: String = "",
                         query: String = "") -> [LearningDeck] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return decks.filter { deck in
            guard deck.kind == kind, goal.isEmpty || deck.goals.contains(goal),
                  level.isEmpty || level == deck.level else { return false }
            guard !needle.isEmpty else { return true }
            return [deck.title.vi, deck.title.en].contains { $0.localizedStandardContains(needle) }
                || deck.cards.contains { card in
                    [card.text, card.vi ?? "", card.meaning ?? "", card.phrase ?? ""]
                        .contains { $0.localizedStandardContains(needle) }
                }
        }
    }
}

// Only stable IDs and scheduling data. The native snapshot is not speakly-backup-1;
// a separate interchange layer must map the supported fields explicitly.
public struct LearningProgress: Codable, Sendable, Equatable {
    public let version: Int
    public internal(set) var lastDeck: String?
    public internal(set) var cursor: [String: String] = [:]
    public internal(set) var completed = Set<String>()
    public internal(set) var bookmarks = Set<String>()
    public internal(set) var reviewDates: [String: String] = [:]
    public internal(set) var intervals: [String: Int] = [:]
    public internal(set) var hints: [String: Int] = [:]
    public internal(set) var turnCounts: [String: Int] = [:]

    public internal(set) var activeRoutine: String?
    /// Bounded local ID only. Visiting a different tab/kind must not lose the last reading passage.
    public private(set) var lastReading: String?
    public var speakingFilters: SpeakingLibraryFilters?

    public init() { version = 1 }

    public func count(_ deck: LearningDeck) -> Int {
        guard deck.kind == .roleplay else { return deck.cards.count }
        return min(deck.cards.count, max(3, min(5, turnCounts[deck.id] ?? 4)))
    }

    public func index(_ deck: LearningDeck) -> Int {
        let limit = count(deck)
        return deck.cards.prefix(limit).firstIndex { $0.id == cursor[deck.id] } ?? 0
    }

    public mutating func setTurns(_ count: Int, in deck: LearningDeck) {
        guard deck.kind == .roleplay, (3...5).contains(count) else { return }
        turnCounts[deck.id] = count
        select(0, in: deck)
    }

    public mutating func select(_ index: Int, in deck: LearningDeck) {
        guard index >= 0, index < count(deck) else { return }
        lastDeck = deck.id
        if deck.kind == .routine { activeRoutine = deck.id }
        if deck.kind == .reading && !deck.isDraft { lastReading = deck.id }
        cursor[deck.id] = deck.cards[index].id
        if deck.kind != .speaking { completed.remove(deck.id) }
    }

    public mutating func finish(_ deck: LearningDeck) {
        completed.insert(deck.id)
        cursor.removeValue(forKey: deck.id)
        if lastDeck == deck.id { lastDeck = nil }
        if activeRoutine == deck.id { activeRoutine = nil }
    }

    public mutating func toggleBookmark(_ card: LearningCard) {
        if !bookmarks.insert(card.id).inserted { bookmarks.remove(card.id) }
    }

    public mutating func usedHint(_ deck: LearningDeck) {
        guard deck.kind == .routine else { return }
        hints[deck.id] = min(3, max(0, min(3, hints[deck.id] ?? 0)) + 1)
    }

    public static func day(_ date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    public func nextRoutineDay(in catalog: LearningCatalog) -> String? {
        catalog.decks.compactMap { deck -> String? in
            guard deck.kind == .routine, let day = reviewDates[deck.id],
                  Self.startOfDay(day) != nil else { return nil }
            return day
        }.min()
    }

    public static func startOfDay(_ day: String, timeZone: TimeZone = .current) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard day.utf8.count == 10, parts.count == 3, (1...9999).contains(parts[0]),
              (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let requested = DateComponents(year: parts[0], month: parts[1], day: parts[2])
        guard let date = calendar.date(from: requested), Self.day(date, timeZone: timeZone) == day else {
            return nil
        }
        return calendar.startOfDay(for: date)
    }

    public func recommendedDays(_ deck: LearningDeck) -> Int {
        guard (hints[deck.id] ?? 0) == 0 else { return 1 }
        return min(30, 2 * min(30, max(0, intervals[deck.id] ?? 0)) + 1)
    }

    public mutating func schedule(_ deck: LearningDeck, tomorrow: Bool = false,
                                  now: Date = Date(), timeZone: TimeZone = .current) {
        guard deck.kind == .routine, index(deck) == 3 else { return }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let days = tomorrow ? 1 : recommendedDays(deck)
        guard let next = calendar.date(byAdding: .day, value: days, to: now) else { return }
        reviewDates[deck.id] = Self.day(next, timeZone: timeZone)
        intervals[deck.id] = days
        hints.removeValue(forKey: deck.id)
        finish(deck)
    }

    public func due(_ deck: LearningDeck, today: String) -> Bool {
        guard deck.kind == .routine, let date = reviewDates[deck.id] else { return false }
        return date <= today
    }
}

public protocol LearningStore: Sendable {
    func catalog() async throws -> LearningCatalog
    func progress() async throws -> LearningProgress
    func save(_ state: LearningProgress) async throws
}

// Reuse P1's permission, cancellation, timeout and replay controls. There is
// deliberately no second position file and no persisted recording in this adapter.
public struct LearningPromptStore: LessonRepository {
    public let card: LearningCard
    public init(card: LearningCard) { self.card = card }
    public func load() -> Lesson {
        let prompt = Prompt(id: card.id, english: card.text, ipa: card.ipa ?? "",
                            vietnamese: card.vi ?? "", tipVI: card.tip?.vi ?? "",
                            tipEN: card.tip?.en ?? "", audio: card.id)
        return Lesson(id: card.id, titleVI: "", titleEN: "", level: card.level ?? "", lines: [prompt])
    }
    public func restore() -> Position? { nil }
    public func save(_ position: Position) {}
}
