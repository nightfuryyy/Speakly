import Foundation

/// Only the allowlisted library preferences go into a web backup. Imported
/// document text, audio, drafts, and bookmarks from the private Files shelf never do.
public struct SpeakingLibraryFilters: Codable, Equatable, Sendable {
    public var category: String?
    public var type: String?
    public var level: String?
    public var query: String?
    public var unfinished: Bool?
    public init() {}

    // The web UI also ignores a stored string longer than 100 UTF-16 units.
    // Keep oversized original values in the wire snapshot, not in a picker or query.
    fileprivate var displayable: Self {
        var copy = self
        if (copy.category?.utf16.count ?? 0) > 100 { copy.category = nil }
        if (copy.query?.utf16.count ?? 0) > 100 { copy.query = nil }
        return copy
    }
}

public extension LearningCatalog {
    /// Choose from this result set only. Replay a completed lesson only if
    /// every matching lesson is complete; an empty result has no launch action.
    static func randomSpeakingPrompt(in matches: [LearningDeck], completed: Set<String>) -> LearningDeck? {
        let speaking = matches.filter { $0.kind == .speaking }
        let pending = speaking.filter { !completed.contains($0.id) }
        return (pending.isEmpty ? speaking : pending).randomElement()
    }

    func speakingLessons(_ filters: SpeakingLibraryFilters, completed: Set<String>) -> [LearningDeck] {
        let lessons = decks.filter { $0.kind == .speaking }
        let category = lessons.contains { ($0.studyCategory ?? "Công việc") == filters.category } ? filters.category : nil
        let level = lessons.contains { $0.level == filters.level } ? filters.level : nil
        return matching(.speaking, level: level ?? "", query: filters.query ?? "").filter { deck in
            let hasAudio = deck.cards.contains { $0.bundledClip != nil }
            return (category == nil || category == (deck.studyCategory ?? "Công việc"))
                && (filters.type != "audio" || hasAudio) && (filters.type != "text" || !hasAudio)
                && (filters.unfinished != true || !completed.contains(deck.id))
        }
    }
}

public enum LearningBackup {
    public static let routine = "speakly-five-minute"
    public static let drills = "speakly-drills"
    public static let filters = "speakly-library-filters"
    public static let groups: Set<String> = [routine, drills, filters]

    struct Entry: Codable, Equatable {
        var id: String
        var step: Int
        var hints: Int?
        var heard: Bool?
        var revealedFor: String?
    }
    struct Routine: Codable, Equatable {
        var reviews: [String: String] = [:]
        var active: Entry?
        var paused: [Entry]?
        var intervals: [String: Int]?
    }

    private static func decks(_ catalog: LearningCatalog, kind: LearningKind, prefix: String) -> [String: LearningDeck] {
        Dictionary(uniqueKeysWithValues: catalog.decks.filter { $0.kind == kind && $0.id.hasPrefix(prefix) }
            .map { (String($0.id.dropFirst(prefix.count)), $0) })
    }

    /// Replace only selected groups. Unknown public/personal IDs remain in the
    /// validated canonical snapshot; they must never bind to a different local row.
    public static func restoring(_ backup: WebStudyBackup, to local: LearningProgress,
                                 catalog: LearningCatalog) throws -> LearningProgress {
        var state = local
        if let done = try backup.group(drills, as: [String].self) {
            let lessons = decks(catalog, kind: .speaking, prefix: "lesson:")
            state.completed.subtract(lessons.values.map(\.id))
            state.completed.formUnion(done.compactMap { lessons[$0]?.id })
        }
        if let value = try backup.group(filters, as: SpeakingLibraryFilters.self) {
            state.speakingFilters = value.displayable
        }
        if let value = try backup.group(routine, as: Routine.self) {
            let known = decks(catalog, kind: .routine, prefix: "routine:")
            let previousFocus = state.lastDeck
            let routineFocus = previousFocus == nil || known.values.contains { $0.id == previousFocus }
            if routineFocus { state.lastDeck = nil }
            state.activeRoutine = nil
            for (id, deck) in known {
                state.reviewDates[deck.id] = value.reviews[id]
                state.intervals[deck.id] = value.intervals?[id]
                state.cursor.removeValue(forKey: deck.id)
                state.hints.removeValue(forKey: deck.id)
                if value.reviews[id] != nil { state.completed.insert(deck.id) }
                else { state.completed.remove(deck.id) }
            }
            for entry in (value.paused ?? []) + [value.active].compactMap({ $0 }) {
                guard let deck = known[entry.id] else { continue }
                guard deck.cards.indices.contains(entry.step) else {
                    state.completed.insert(deck.id)
                    state.cursor.removeValue(forKey: deck.id)
                    continue
                }
                state.cursor[deck.id] = deck.cards[entry.step].id
                state.hints[deck.id] = entry.hints
                state.completed.remove(deck.id)
            }
            if let active = value.active, active.step < 4, let deck = known[active.id] {
                state.activeRoutine = deck.id
                if routineFocus { state.lastDeck = deck.id }
            }
        }
        return state
    }

    /// Project changes from the actual native screens, not a second copy of
    /// app settings. Preserve unrecognized IDs and web-only optional metadata.
    public static func changes(from old: LearningProgress, to new: LearningProgress,
                               in backup: WebStudyBackup, catalog: LearningCatalog) throws -> WebStudyBackup {
        var result = WebStudyBackup()
        if old.speakingFilters != new.speakingFilters {
            try result.setGroup(filters, value: new.speakingFilters ?? SpeakingLibraryFilters())
        }
        let known = decks(catalog, kind: .speaking, prefix: "lesson:")
        let changed = known.filter { old.completed.contains($0.value.id) != new.completed.contains($0.value.id) }
        if !changed.isEmpty {
            var ids = try backup.group(drills, as: [String].self) ?? []
            ids.removeAll { changed[$0] != nil }
            ids.append(contentsOf: changed.filter { new.completed.contains($0.value.id) }.keys.sorted())
            try result.setGroup(drills, value: ids)
        }
        let routines = decks(catalog, kind: .routine, prefix: "routine:")
        let active = new.activeRoutine ?? (new.lastDeck?.hasPrefix("routine:") == true ? new.lastDeck : nil)
        let oldActive = old.activeRoutine ?? (old.lastDeck?.hasPrefix("routine:") == true ? old.lastDeck : nil)
        let dirty = routines.filter { _, deck in
            let id = deck.id
            return old.cursor[id] != new.cursor[id] || old.hints[id] != new.hints[id]
                || old.reviewDates[id] != new.reviewDates[id] || old.intervals[id] != new.intervals[id]
                || old.completed.contains(id) != new.completed.contains(id)
                || (active != oldActive && (active == id || oldActive == id))
        }
        if !dirty.isEmpty {
            var data = try backup.group(routine, as: Routine.self) ?? Routine()
            let priorEntries = (data.paused ?? []) + [data.active].compactMap { $0 }
            // If a local session takes focus, don't erase an unknown online
            // session: it can still be resumed on web from the paused list.
            if let prior = data.active, active != nil, active != "routine:" + prior.id,
               dirty[prior.id] == nil, prior.step < 4 {
                var list = data.paused ?? []
                list.removeAll { $0.id == prior.id }
                list.append(prior)
                data.paused = list
            }
            if let focus = data.active, dirty[focus.id] != nil { data.active = nil }
            data.paused?.removeAll { dirty[$0.id] != nil }
            for id in dirty.keys.sorted() {
                guard let deck = dirty[id] else { continue }
                data.reviews[id] = new.reviewDates[deck.id]
                if let days = new.intervals[deck.id] {
                    if data.intervals == nil { data.intervals = [:] }
                    data.intervals?[id] = days
                } else { data.intervals?.removeValue(forKey: id) }
                var entry = priorEntries.last { $0.id == id } ?? Entry(id: id, step: 0)
                entry.hints = new.hints[deck.id]
                if new.cursor[deck.id] != nil {
                    entry.step = new.index(deck)
                    if active == deck.id { data.active = entry }
                    else {
                        if data.paused == nil { data.paused = [] }
                        data.paused?.append(entry)
                    }
                } else if new.completed.contains(deck.id), oldActive == deck.id, active == nil {
                    entry.step = 4
                    data.active = entry
                }
            }
            try result.setGroup(routine, value: data)
        }
        return result
    }
}
