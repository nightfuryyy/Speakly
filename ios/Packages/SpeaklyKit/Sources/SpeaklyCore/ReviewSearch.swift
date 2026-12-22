import Foundation

public enum ReviewDeckScope: String, CaseIterable, Sendable { case all, personal, starter }

/// Immutable snapshot index. The workspace builds this outside the UI actor
/// at load/commit, not on every redraw, minute tick, or key press.
public struct ReviewQueue: Sendable {
    public struct Summary: Sendable {
        public let first: ReviewCard?
        public let newCount: Int
        public let dueCount: Int
        public var total: Int { newCount + dueCount }
    }

    private let ordered: [(card: ReviewCard, dueAt: Double)]
    private let fresh: [ReviewCard]

    init(cards: [ReviewCard], schedule: [String: ReviewInterval]) {
        ordered = cards.compactMap { card -> (card: ReviewCard, dueAt: Double)? in
            guard let date = schedule[card.id]?.dueAt else { return nil }
            return (card, date)
        }.sorted { $0.dueAt < $1.dueAt }
        fresh = cards.filter { schedule[$0.id] == nil }
    }

    var deadline: Date? { ordered.first.map { Date(timeIntervalSince1970: $0.dueAt / 1_000) } }

    public func summary(now: Date) -> Summary {
        let cutoff = now.timeIntervalSince1970 * 1_000
        var low = 0
        var high = ordered.count
        while low < high {
            let mid = low + (high - low) / 2
            if ordered[mid].dueAt <= cutoff { low = mid + 1 }
            else { high = mid }
        }
        return Summary(first: low > 0 ? ordered.first?.card : fresh.first,
                       newCount: fresh.count, dueCount: low)
    }

    /// Session-local skip. Selecting a different deck never changes the schedule.
    public func summary(now: Date, skipping ids: Set<String>) -> Summary {
        let all = summary(now: now)
        guard !ids.isEmpty else { return all }
        let due = ordered.prefix(all.dueCount).lazy.filter { !ids.contains($0.card.id) }
        let new = fresh.lazy.filter { !ids.contains($0.id) }
        return Summary(first: due.first?.card ?? new.first, newCount: new.count, dueCount: due.count)
    }

    /// New or due right now. False once the card is graded, or a restore schedules it later.
    func isWaiting(_ id: String, now: Date) -> Bool {
        fresh.contains { $0.id == id }
            || ordered.prefix(summary(now: now).dueCount).contains { $0.card.id == id }
    }

    func ready(now: Date) -> [ReviewCard] {
        ordered.prefix(summary(now: now).dueCount).map { $0.card } + fresh
    }
}

public struct ReviewOrigin: Sendable, Hashable {
    public let id: String
    public let text: String

    public func locate(in catalog: LearningCatalog) -> (deck: LearningDeck, index: Int)? {
        for deck in catalog.decks where deck.kind == .topic {
            if let index = deck.cards.firstIndex(where: { $0.webSentenceID == id && $0.text == text }) {
                return (deck, index)
            }
        }
        return nil
    }
}

public struct ReviewSearchRequest: Sendable, Equatable {
    public let snapshot: UUID
    public let kind: ReviewKind
    public let needle: String
    public let offset: Int
    public static let pageSize = 40

    public init(page: ReviewPage, kind: ReviewKind, needle: String, offset: Int) {
        self.snapshot = page.searchIdentity
        self.kind = kind
        self.needle = String(needle.prefix(240)).trimmingCharacters(in: .whitespacesAndNewlines)
        self.offset = max(0, offset)
    }
}

public struct ReviewSearchResult: Sendable {
    public let request: ReviewSearchRequest
    public let total: Int
    public let cards: [ReviewCard]
}

/// One index per active kind/snapshot, owned by a single screen. Search folds
/// accents, unlike spoken recall, which remains accent-sensitive. Store only
/// offsets of hits; render at most one page regardless of the import size.
public actor ReviewSearchIndex {
    private var snapshot: UUID?
    private var kind: ReviewKind?
    private var folded: [(String, String)] = []
    private var searched: String?
    private var hits: [Int] = []
    private(set) var buildCount = 0
    public init() {}

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "vi"))
            .replacingOccurrences(of: "đ", with: "d")
    }

    public func result(_ request: ReviewSearchRequest, in page: ReviewPage) throws -> ReviewSearchResult {
        try Task.checkCancellation()
        guard page.searchIdentity == request.snapshot else { throw ReviewDataError.staleRevision }
        let cards = page.cards(request.kind)
        if snapshot != request.snapshot || kind != request.kind {
            snapshot = request.snapshot
            kind = request.kind
            folded = []
            hits = []
            searched = nil
        }
        let text = Self.fold(request.needle)
        if text.isEmpty {
            return ReviewSearchResult(request: request, total: cards.count,
                                      cards: Array(cards.dropFirst(request.offset).prefix(ReviewSearchRequest.pageSize)))
        }
        if folded.count != cards.count {
            var values: [(String, String)] = []
            values.reserveCapacity(cards.count)
            for card in cards {
                try Task.checkCancellation()
                values.append((Self.fold(card.front), Self.fold(card.back)))
            }
            try Task.checkCancellation()
            folded = values
            buildCount += 1
        }
        if searched != text {
            var matches: [Int] = []
            for index in folded.indices {
                try Task.checkCancellation()
                let pair = folded[index]
                if pair.0.contains(text) || pair.1.contains(text) { matches.append(index) }
            }
            try Task.checkCancellation()
            hits = matches
            searched = text
        }
        let slice = hits.dropFirst(request.offset).prefix(ReviewSearchRequest.pageSize)
        return ReviewSearchResult(request: request, total: hits.count, cards: slice.map { cards[$0] })
    }
}
