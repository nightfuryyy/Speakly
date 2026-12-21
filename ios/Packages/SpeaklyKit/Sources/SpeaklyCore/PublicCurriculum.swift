import Foundation
import CoreFoundation

/// Only /__speakly/content has this public wire contract. The native renderer
/// only requests types with a validated adapter; no arbitrary IDs or file URLs.
public enum CurriculumKind: String, CaseIterable, Sendable {
    case topic, film, dialogue, song, lesson, situation, passage, interview, watch
    case ipa, word, vocabulary, stress, endings, linking

    public static let readable: [Self] = [.topic, .passage, .lesson, .situation, .interview, .vocabulary]
    public static let media: [Self] = [.film, .dialogue, .song, .watch]
    public static let pronunciation: [Self] = [.ipa, .word, .stress, .endings, .linking]
    public static let loadable = readable + media + pronunciation
    public func validID(_ id: String) -> Bool {
        id.hasPrefix(rawValue + ":") && InterviewTrack.validSlug(String(id.dropFirst(rawValue.count + 1)))
    }

    public func validCursor(_ cursor: String) -> Bool {
        guard cursor.utf8.count <= 160, let colon = cursor.firstIndex(of: ":"),
              let number = UInt32(cursor[..<colon]), String(number) == String(cursor[..<colon]) else { return false }
        return validID(String(cursor[cursor.index(after: colon)...]))
    }
}

public enum PublicLessonSource: String, Sendable {
    case bundled, online
}

@MainActor public protocol PublicSourcePreferenceStore {
    func read() -> PublicLessonSource
    func write(_ source: PublicLessonSource)
}

public protocol PublicCurriculumTransport: Sendable {
    func page(kind: CurriculumKind, after: String?, timeout: TimeInterval) async throws -> Data
}

public enum PublicCurriculumError: Error, Sendable, Equatable {
    case unavailable, invalidPage, cursor, noLessons, unsupported, overLimit
}

struct CurriculumPage {
    typealias Record = [String: Any]
    let items: [Any]
    let skipped: Int
    let next: String?

    static func number(_ value: Any?, to maximum: Int) -> Int? {
        guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
              n.doubleValue.isFinite, let result = Int(exactly: n.doubleValue),
              result >= 0, result <= maximum else { return nil }
        return result
    }

    init(_ data: Data, kind: CurriculumKind) throws {
        guard data.count <= PublicCurriculum.pageLimit,
              let page = try? JSONSerialization.jsonObject(with: data) as? Record,
              page["kind"] as? String == kind.rawValue,
              let items = page["items"] as? [Any], items.count <= 24,
              let raw = page["next"] else { throw PublicCurriculumError.invalidPage }
        self.items = items
        if let n = page["skipped"] {
            guard let count = Self.number(n, to: 24 - items.count) else { throw PublicCurriculumError.invalidPage }
            skipped = count
        } else { skipped = 0 }
        if raw is NSNull { next = nil }
        else if let cursor = raw as? String, kind.validCursor(cursor) { next = cursor }
        else { throw PublicCurriculumError.cursor }
    }
}

/// A transient, value-typed snapshot. The catalog and recordings are never sent.
/// Session order follows the original slots; new stable IDs append at the end.
public struct PublicCurriculum: Sendable {
    public static let pageLimit = 384 * 1_024
    public static let maxPages = 16
    public static let totalLimit = 2 * 1_024 * 1_024
    public let kind: CurriculumKind
    public private(set) var decks: [LearningDeck]
    public private(set) var tracks: [InterviewTrack]
    public private(set) var publicTrackIDs = Set<String>()
    public private(set) var publicDeckIDs = Set<String>()
    private(set) var pronunciationRows: [PublicPronunciation] = []
    public private(set) var films: [MediaLibrary.Film] = []
    public private(set) var dialogues: [PublicDialogue] = []
    public private(set) var songs: [MediaLibrary.Song] = []
    public private(set) var watch: [MediaLibrary.Watch] = []
    public private(set) var accepted = Set<String>()
    public private(set) var skipped = 0
    public private(set) var pages = 0

    public init(offline: LearningCatalog, kind: CurriculumKind) {
        self.kind = kind
        tracks = kind == .interview ? InterviewTrack.bundled : []
        decks = offline.decks.filter { deck in
            switch kind {
            case .topic: return deck.kind == .topic || deck.kind == .reply
            case .passage: return deck.kind == .reading
            case .lesson: return deck.kind == .speaking
            case .situation: return deck.kind == .routine && !deck.id.contains("#")
            case .vocabulary: return deck.kind == .vocabulary
            default: return false
            }
        }
    }

    /// Do not retarget progress for a bundled ID if a remote row changes
    /// any existing step's identity or prompt. The separate public preview
    /// may show it with independent progress; normal routes keep this fallback.
    public func compatibleDecks(with offline: LearningCatalog) -> [LearningDeck] {
        let bundled = Dictionary(uniqueKeysWithValues: offline.decks.map { ($0.id, $0) })
        return decks.filter { candidate in
            guard publicDeckIDs.contains(candidate.id) else { return false }
            guard let prior = bundled[candidate.id] else { return true }
            guard prior.kind == candidate.kind, candidate.cards.count >= prior.cards.count else { return false }
            return zip(prior.cards, candidate.cards).allSatisfy {
                $0.0.id == $0.1.id && $0.0.text == $0.1.text
            }
        }
    }

    /// Returns an entire validated set or throws. A partial or cancelled fetch
    /// never replaces the last good set and cannot redirect a running exercise.
    public static func read(_ kind: CurriculumKind, offline: LearningCatalog,
                            using source: any PublicCurriculumTransport,
                            clock: any AITime = SystemAITime()) async throws -> Self {
        // One deadline covers networking, cursor validation and projection.
        let deadline = clock.monotonicSeconds() + 30
        func remaining() throws -> TimeInterval {
            try Task.checkCancellation()
            let duration = deadline - clock.monotonicSeconds()
            guard duration > 0 else { throw PublicCurriculumError.unavailable }
            return duration
        }
        guard CurriculumKind.loadable.contains(kind) else { throw PublicCurriculumError.unsupported }
        let catalog: PronunciationCatalog?
        if CurriculumKind.pronunciation.contains(kind) {
            guard let library = source as? any PronunciationLibrary else { throw PublicCurriculumError.unsupported }
            catalog = try await library.catalog()
        } else { catalog = nil }
        var next: String?
        var previous = Set<String>()
        var result = Self(offline: offline, kind: kind)
        var total = 0
        repeat {
            try Task.checkCancellation()
            guard result.pages < Self.maxPages else { throw PublicCurriculumError.overLimit }
            let raw = try await source.page(kind: kind, after: next, timeout: min(12, try remaining()))
            _ = try remaining()
            guard raw.count <= Self.pageLimit, raw.count <= Self.totalLimit - total
            else { throw PublicCurriculumError.overLimit }
            total += raw.count
            let page = try CurriculumPage(raw, kind: kind)
            next = page.next
            if let next, !previous.insert(next).inserted { throw PublicCurriculumError.cursor }
            result.pages += 1
            result.skipped += page.skipped
            for item in page.items {
                try Task.checkCancellation()
                guard let row = item as? CurriculumPage.Record,
                      let id = row["id"] as? String, kind.validID(id), !result.accepted.contains(id),
                      let exercise = row["exercise"] as? CurriculumPage.Record,
                      let projection = try? CurriculumAdapter.project(kind, id: id, item: exercise, offline: offline, pronunciation: catalog)
                else { result.skipped += 1; continue }
                result.add(projection)
                result.accepted.insert(id)
            }
        } while next != nil
        _ = try remaining()
        guard !result.accepted.isEmpty else { throw PublicCurriculumError.noLessons }
        return result
    }

    private mutating func add(_ item: CurriculumAdapter.Projection) {
        switch item {
        case let .pronunciation(row): pronunciationRows.append(row)
        case let .film(value): films.append(value)
        case let .dialogue(value): dialogues.append(value)
        case let .song(value): songs.append(value)
        case let .watch(value): watch.append(value)
        case let .track(value):
            publicTrackIDs.insert(value.id)
            if let index = tracks.firstIndex(where: { $0.id == value.id }) { tracks[index] = value }
            else { tracks.append(value) }
        case let .decks(rows):
            for row in rows {
                publicDeckIDs.insert(row.id)
                if let index = decks.firstIndex(where: { $0.id == row.id }) { decks[index] = row }
                else { decks.append(row) }
            }
        case let .vocabulary(group, item):
            if let index = decks.firstIndex(where: { $0.id == group.id }) {
                publicDeckIDs.insert(group.id)
                let deck = decks[index]
                var cards = deck.cards
                if let slot = cards.firstIndex(where: { $0.id == item.id }) { cards[slot] = item }
                else { cards.append(item) }
                decks[index] = LearningDeck(id: deck.id, kind: .vocabulary, title: deck.title,
                                            level: deck.level, goals: deck.goals, cards: cards)
            }
        }
    }
}

/// Keep public exercises in memory; only the separate local learning progress
/// store ever writes positional IDs. Refresh errors do not erase a good set.
public struct PublicCurriculumCache: Sendable {
    private var sets: [CurriculumKind: PublicCurriculum] = [:]
    public init() {}

    public subscript(kind: CurriculumKind) -> PublicCurriculum? { sets[kind] }

    public mutating func install(_ next: PublicCurriculum) throws {
        guard !next.accepted.isEmpty else { throw PublicCurriculumError.noLessons }
        if next.skipped > 0, let old = sets[next.kind], !old.accepted.isSubset(of: next.accepted) {
            throw PublicCurriculumError.invalidPage
        }
        sets[next.kind] = next
    }

    public mutating func clear() { sets.removeAll() }
}

public extension LearningCatalog {
    func preferringPublic(_ downloads: [PublicCurriculum]) -> LearningCatalog {
        guard !downloads.isEmpty else { return self }
        let publicDecks = downloads.flatMap { $0.compatibleDecks(with: self) }
        let additions = Dictionary(publicDecks.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let existing = Set(decks.map(\.id))
        var added = Set<String>()
        let new = publicDecks.filter { !existing.contains($0.id) && added.insert($0.id).inserted }
        return LearningCatalog(schema: schema, siteSHA: siteSHA,
                               decks: decks.map { additions[$0.id] ?? $0 } + new)
    }
}
