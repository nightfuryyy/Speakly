import Foundation

public enum ReviewDataError: Error, Equatable, Sendable {
    case invalidDocument, unsupportedVersion, fileTooLarge, emptyBackup
    case invalidGroup(String), invalidEntry, duplicateCard, staleRevision, unreadableSnapshot
    case recoveryRequired
}

public enum ReviewKind: Sendable { case sentence, flashcard }
public enum ReviewGrade: Sendable { case again, good, easy }

/// Delays match Review.jsx and Flashcards.jsx: absolute 24-hour days, not calendar arithmetic.
public struct ReviewInterval: Codable, Equatable, Sendable {
    public let days: Int
    public let dueAt: Double  // JavaScript epoch milliseconds, including older fractional entries.

    public init(days: Int, dueAt: Double) throws {
        guard (0...180).contains(days), dueAt.isFinite, (0..<8.64e15).contains(dueAt) else {
            throw ReviewDataError.invalidEntry
        }
        self.days = days
        self.dueAt = dueAt
    }

    public init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(days: fields.decode(Int.self, forKey: .days),
                      dueAt: fields.decode(Double.self, forKey: .dueAt))
    }

    public static func next(_ kind: ReviewKind, grade: ReviewGrade, previous: Self?,
                            nowMS: Double) throws -> Self {
        let limit = kind == .sentence ? 180 : 120
        let prior = previous?.days ?? 0
        guard prior <= limit, nowMS.isFinite, nowMS >= 0 else { throw ReviewDataError.invalidEntry }
        let days: Int
        switch grade {
        case .again: days = 0
        case .good: days = min(limit, max(1, prior * 2))
        case .easy:
            let scaled = kind == .sentence ? (prior * 5 + 1) / 2 : prior * 3
            days = min(limit, max(3, scaled))
        }
        return try Self(days: days, dueAt: nowMS + (days == 0 ? 600_000 : Double(days) * 86_400_000))
    }

    /// Saved items retain insertion order. Missing remote lessons stay saved, not reinterpreted.
    public static func queue(_ ids: [String], schedule: [String: Self], nowMS: Double,
                             available: Set<String>? = nil, seen: Set<String> = [],
                             includeFuture: Bool = false) -> [String] {
        var visited = seen
        return ids.filter { id in
            visited.insert(id).inserted && (available?.contains(id) ?? true)
                && (includeFuture || (schedule[id]?.dueAt ?? 0) <= nowMS)
        }
    }

    /// Badge only: local calendar-day boundaries can span 23 or 25 hours (reviewDates.js).
    public static func tomorrowCount(_ ids: [String], schedule: [String: Self],
                                     now: Date, calendar: Calendar = .current) -> Int {
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
              let interval = calendar.dateInterval(of: .day, for: tomorrow) else { return 0 }
        let lower = interval.start.timeIntervalSince1970 * 1_000
        let upper = interval.end.timeIntervalSince1970 * 1_000
        return ids.reduce(0) { count, id in
            guard let due = schedule[id]?.dueAt else { return count }
            return count + (due >= lower && due < upper ? 1 : 0)
        }
    }
}

public struct ReviewCard: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let front: String
    public let back: String
    public let example: String?
    public let source: String?

    public init(id: String, front: String, back: String, example: String? = nil, source: String? = nil) {
        self.id = id
        self.front = front
        self.back = back
        self.example = example
        self.source = source
    }

    /// Match the web's NFC + lowercase + Unicode letter/number comparison (not its accent-free search).
    public static func comparable(_ value: String) -> String {
        let normalized = value.lowercased().precomposedStringWithCanonicalMapping
        let kept = normalized.replacingOccurrences(of: #"[^\p{L}\p{N}\s]"#, with: "",
                                                   options: .regularExpression)
        return kept.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// Recall uses the same accent-sensitive normalization as the web.
    /// A different wording is a prompt to self-assess, not a wrong grade.
    public func matches(_ answer: String, reversed: Bool) -> Bool {
        let expected = Self.comparable(reversed ? front : back)
        return !expected.isEmpty && Self.comparable(answer) == expected
    }

    fileprivate var fingerprint: [String] { [Self.comparable(front), Self.comparable(back)] }

    fileprivate func cleaned(id: String) throws -> Self {
        func trim(_ value: String?) -> String {
            (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !trim(front).isEmpty, !trim(back).isEmpty else { throw ReviewDataError.invalidEntry }
        return Self(id: id, front: trim(front), back: trim(back), example: trim(example), source: trim(source))
    }
}

public struct ReviewDeck: Codable, Sendable, Equatable {
    public private(set) var cards: [ReviewCard] = []
    public private(set) var schedule: [String: ReviewInterval] = [:]

    public init() {}

    public mutating func upsert(_ card: ReviewCard) throws {
        let cleaned = try card.cleaned(id: card.id)
        guard WebStudyBackup.isID(card.id), !card.id.hasPrefix("starter-"),
              cleaned.front.utf16.count <= 400, cleaned.back.utf16.count <= 400,
              (cleaned.example?.utf16.count ?? 0) <= 600, (cleaned.source?.utf16.count ?? 0) <= 140
        else { throw ReviewDataError.invalidEntry }
        let fingerprint = cleaned.fingerprint
        guard !cards.contains(where: { $0.id != card.id && $0.fingerprint == fingerprint })
        else { throw ReviewDataError.duplicateCard }
        if let index = cards.firstIndex(where: { $0.id == card.id }) {
            cards[index] = cleaned
        } else {
            cards.append(cleaned)
        }
    }

    public mutating func remove(id: String) {
        guard let index = cards.firstIndex(where: { $0.id == id }) else { return }
        cards.remove(at: index)
        schedule.removeValue(forKey: id)
    }

    public mutating func grade(id: String, _ value: ReviewGrade, nowMS: Double,
                               starterIDs: Set<String> = []) throws {
        guard starterIDs.contains(id) || cards.contains(where: { $0.id == id }) else {
            throw ReviewDataError.invalidEntry
        }
        schedule[id] = try ReviewInterval.next(.flashcard, grade: value, previous: schedule[id], nowMS: nowMS)
    }

    /// speakly-cards-1 MERGES, unlike a speakly-backup-1 group, which REPLACES the whole deck.
    /// User cards receive fresh IDs; built-in cards keep their stable IDs. Never change existing due dates.
    public mutating func mergeCards(_ bytes: Data, starterIDs: Set<String>,
                                    newID: () -> String = { UUID().uuidString.lowercased() })
        throws -> (added: Int, restored: Int) {
        let incoming = try WebStudyBackup.readCardFile(bytes)
        var merged = self
        var reserved = Set(cards.map(\.id)).union(schedule.keys).union(starterIDs)
        var identities = Set(cards.map(\.fingerprint))
        var restored = 0
        for id in starterIDs where merged.schedule[id] == nil {
            if let entry = incoming.schedule[id] {
                merged.schedule[id] = entry
                restored += 1
            }
        }
        for card in incoming.cards where identities.insert(card.fingerprint).inserted {
            let id = newID()
            guard WebStudyBackup.isID(id), !id.hasPrefix("starter-"), reserved.insert(id).inserted else {
                throw ReviewDataError.invalidEntry
            }
            merged.cards.append(try card.cleaned(id: id))
            if let entry = incoming.schedule[card.id] {
                merged.schedule[id] = entry
                restored += 1
            }
        }
        let added = merged.cards.count - cards.count
        self = merged
        return (added, restored)
    }

    public func cardFile() throws -> Data {
        struct File: Encodable {
            let format = "speakly-cards-1"
            let cards: [ReviewCard]
            let schedule: [String: ReviewInterval]
        }
        let data = try JSONEncoder().encode(File(cards: cards, schedule: schedule))
        _ = try WebStudyBackup.readCardFile(data)
        return data
    }
}
