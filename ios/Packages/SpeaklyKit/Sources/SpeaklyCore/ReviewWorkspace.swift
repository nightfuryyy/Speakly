import Foundation

public struct ReviewCatalog: Decodable, Sendable {
    public let rows: [ReviewCard]
    public let starters: [ReviewCard]

    public static func decode(_ data: Data) throws -> Self {
        let value = try JSONDecoder().decode(Self.self, from: data)
        let rowIDs = value.rows.map(\.id)
        let starterIDs = Set(value.starters.map(\.id))
        guard rowIDs == (0..<22).flatMap({ slot in (0..<8).map { "\(slot)-\($0)" } }),
              starterIDs.count == 28, value.starters.count == 28 else {
            throw ReviewDataError.invalidDocument
        }
        for card in value.starters {
            guard card.id.hasPrefix("starter-"),
                  let row = value.rows.first(where: { "starter-" + $0.id == card.id }),
                  row.front == card.front, row.back == card.back else {
                throw ReviewDataError.invalidEntry
            }
        }
        return value
    }
}

public struct SpeakingStats: Codable, Sendable {
    public var days: [String: Int] = [:]
    public var done: [String] = []

    public static func localDay(_ date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }
}

public enum ReviewChange: Sendable {
    case pace(SamplePace)
    case toggle(String)
    case practice(String?, String) // optional bundled topic ID; all valid turns count toward their day
    case upsert(ReviewCard)
    case delete(String)
    case grade(ReviewKind, String, ReviewGrade, Double)
}

public struct ReviewPage: Sendable {
    public let revision: UUID?
    public let recovered: Bool
    public let deck: ReviewDeck
    public let stars: [String]
    public let schedule: [String: ReviewInterval]
    public let pace: SamplePace
    public let stats: SpeakingStats
    public let catalog: ReviewCatalog
    public let searchIdentity = UUID()
    public let sentences: [ReviewCard]
    public let flashcards: [ReviewCard]
    private let reviewCardBytes: Data?
    private let sentenceQueue: ReviewQueue
    private let personalQueue: ReviewQueue
    private let starterQueue: ReviewQueue
    private let flashcardQueue: ReviewQueue

    public init(_ study: WebStudyBackup, catalog: ReviewCatalog, revision: UUID?, recovered: Bool) throws {
        self.catalog = catalog
        self.revision = revision
        self.recovered = recovered
        reviewCardBytes = study.reviewCardBytes
        deck = try study.deck()
        let ids = deck.cards.map(\.id)
        guard Set(ids).count == ids.count,
              !ids.contains(where: { $0.hasPrefix("starter-") }) else {
            throw ReviewDataError.duplicateCard
        }
        stars = try study.group("speakly-stars", as: [String].self) ?? []
        schedule = try study.group("speakly-review", as: [String: ReviewInterval].self) ?? [:]
        let speed = try study.group("speakly-rate", as: Double.self) ?? 1
        guard let value = SamplePace(rawValue: speed) else { throw ReviewDataError.invalidEntry }
        pace = value
        stats = try study.group("speakly-stats", as: SpeakingStats.self) ?? SpeakingStats()
        let rows = Dictionary(uniqueKeysWithValues: catalog.rows.map { ($0.id, $0) })
        var seen = Set<String>()
        sentences = stars.compactMap { seen.insert($0).inserted ? rows[$0] : nil }
        flashcards = deck.cards + catalog.starters
        sentenceQueue = ReviewQueue(cards: sentences, schedule: schedule)
        personalQueue = ReviewQueue(cards: deck.cards, schedule: deck.schedule)
        starterQueue = ReviewQueue(cards: catalog.starters, schedule: deck.schedule)
        flashcardQueue = ReviewQueue(cards: flashcards, schedule: deck.schedule)
    }

    public var starterIDs: Set<String> { Set(catalog.starters.map(\.id)) }
    public func cards(_ kind: ReviewKind) -> [ReviewCard] { kind == .sentence ? sentences : flashcards }
    public func intervals(_ kind: ReviewKind) -> [String: ReviewInterval] {
        kind == .sentence ? schedule : deck.schedule
    }

    public func queue(_ kind: ReviewKind, deck: ReviewDeckScope = .all) -> ReviewQueue {
        guard kind == .flashcard else { return sentenceQueue }
        switch deck {
        case .all: return flashcardQueue
        case .personal: return personalQueue
        case .starter: return starterQueue
        }
    }

    /// Global entry points include every new bookmark but exclude unstudied starter cards.
    public func reviewCounts(now: Date) -> (cards: Int, sentences: Int) {
        (flashcardQueue.summary(now: now).dueCount, sentenceQueue.summary(now: now).total)
    }

    /// Never count unscheduled starter cards or unresolved remote IDs.
    public func firstDeadline(_ kind: ReviewKind) -> Date? { queue(kind).deadline }

    public func due(_ kind: ReviewKind, now: Date) -> [ReviewCard] { queue(kind).ready(now: now) }

    /// Only a bundled starter card or a known bookmark can return to its
    /// source. A custom card with the same spelling or ID must never qualify.
    public func source(of card: ReviewCard, kind: ReviewKind) -> ReviewOrigin? {
        let id: String
        switch kind {
        case .sentence:
            guard stars.contains(card.id) else { return nil }
            id = card.id
        case .flashcard:
            guard catalog.starters.contains(card) else { return nil }
            id = String(card.id.dropFirst("starter-".count))
        }
        guard let row = catalog.rows.first(where: { $0.id == id }),
              row.front == card.front, row.back == card.back else { return nil }
        return ReviewOrigin(id: id, text: row.front)
    }

    public func applying(_ change: ReviewChange, to source: WebStudyBackup) throws -> WebStudyBackup {
        var result = source
        var updated = deck
        switch change {
        case .pace(let value):
            try result.setGroup("speakly-rate", value: value.rawValue)
        case .toggle(let id):
            guard catalog.rows.contains(where: { $0.id == id }) else { throw ReviewDataError.invalidEntry }
            var ids = stars
            if ids.contains(id) { ids.removeAll { $0 == id } }
            else { ids.insert(id, at: 0) }
            try result.setGroup("speakly-stars", value: ids)
        case .practice(let id, let day):
            if let id, !catalog.rows.contains(where: { $0.id == id }) { throw ReviewDataError.invalidEntry }
            var latest = stats
            latest.days[day, default: 0] += 1
            if let id, !latest.done.contains(id) { latest.done.append(id) }
            try result.setGroup("speakly-stats", value: latest)
        case .upsert(let card):
            try updated.upsert(card)
            try result.updateDeck(updated)
        case .delete(let id):
            guard updated.cards.contains(where: { $0.id == id }) else { throw ReviewDataError.invalidEntry }
            updated.remove(id: id)
            try result.updateDeck(updated)
        case .grade(let kind, let id, let value, let milliseconds):
            switch kind {
            case .sentence:
                guard sentences.contains(where: { $0.id == id }) else { throw ReviewDataError.invalidEntry }
                try result.gradeSentence(id: id, value, nowMS: milliseconds)
            case .flashcard:
                try updated.grade(id: id, value, nowMS: milliseconds, starterIDs: starterIDs)
                if result.reviewCardBytes == reviewCardBytes {
                    try result.updateSchedule(updated)
                } else {
                    try result.updateDeck(updated)
                }
            }
        }
        return result
    }
}

public protocol ReviewWorkspace: Sendable {
    func open() async throws -> ReviewPage
    func save(_ change: ReviewChange, revision: UUID?) async throws -> ReviewPage
}
