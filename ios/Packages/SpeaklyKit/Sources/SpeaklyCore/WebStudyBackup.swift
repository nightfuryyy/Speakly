import CoreFoundation
import Foundation

/// A validated projection of the web's eleven backup groups. Not a device snapshot
/// and never a /progress request. Do not use a general preferences dictionary here.
public struct WebStudyBackup: Sendable, Equatable {
    private typealias Object = [String: Any]
    private typealias Rules = WebBackupRules
    public static let interviewProfileGroup = "speakly-interview-profile"
    private static let profile = interviewProfileGroup
    private static let flashcards = "speakly-flashcards"
    public static let maximumBytes = 20_000_000
    public static let cardFileMaximumBytes = 10_000_000
    public static let groupNames: Set<String> = [
        "speakly-stats", "speakly-stars", "speakly-rate", "speakly-dictation",
        "speakly-dictation-mistakes", "speakly-review", "speakly-five-minute",
        "speakly-drills", "speakly-library-filters", flashcards, profile,
    ]
    private var values: [String: Data] = [:]
    public private(set) var skippedGroupCount = 0
    public private(set) var skippedInterviewProfile = false
    public var includedGroups: [String] { values.keys.sorted() }

    public init() {}

    private static func encode(_ object: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: object,
                                   options: [.sortedKeys, .fragmentsAllowed, .withoutEscapingSlashes])
    }

    static func isID(_ id: String) -> Bool { Rules.id(id) }

    public static func read(_ bytes: Data, includeProfile: Bool = false) throws -> Self {
        guard bytes.count <= maximumBytes else { throw ReviewDataError.fileTooLarge }
        guard let document = try JSONSerialization.jsonObject(with: bytes) as? Object,
              let data = document["data"] as? Object else { throw ReviewDataError.invalidDocument }
        guard document["format"] as? String == "speakly-backup-1" else {
            throw ReviewDataError.unsupportedVersion
        }
        var result = Self()
        for (name, object) in data {
            guard groupNames.contains(name) else {
                result.skippedGroupCount += 1
                continue
            }
            if name == profile && !includeProfile {
                result.skippedInterviewProfile = true
                result.skippedGroupCount += 1
                continue
            }
            guard Rules.valid(name, object) else { throw ReviewDataError.invalidGroup(name) }
            if name == profile, var fields = object as? Object {
                fields["remember"] = true
                result.values[name] = try encode(fields)
            } else {
                result.values[name] = try encode(object)
            }
        }
        guard !result.values.isEmpty else { throw ReviewDataError.emptyBackup }
        return result
    }

    /// Narrow a validated file to the groups explicitly chosen in a transfer preview.
    public func selecting(_ groups: Set<String>) -> Self {
        var result = Self()
        result.values = values.filter { groups.contains($0.key) }
        return result
    }

    /// Existing, unselected groups survive a restore. Preview includedGroups before applying.
    public func applying(_ selection: Self) -> Self {
        var result = Self()
        result.values = values.merging(selection.values) { _, replacement in replacement }
        return result
    }

    /// The profile requires a fresh explicit opt-in at export even when imported earlier.
    public func export(at date: Date = Date(), includeProfile: Bool = false) throws -> Data {
        var data: Object = [:]
        for (name, bytes) in values where name != Self.profile || includeProfile {
            data[name] = try JSONSerialization.jsonObject(with: bytes, options: [.fragmentsAllowed])
        }
        guard !data.isEmpty else { throw ReviewDataError.emptyBackup }
        let file = try Self.encode(["format": "speakly-backup-1",
                                    "exportedAt": date.ISO8601Format(.init(includingFractionalSeconds: true)),
                                    "data": data] as Object)
        guard file.count <= Self.maximumBytes else { throw ReviewDataError.fileTooLarge }
        return file
    }

    public func group<T: Decodable>(_ name: String, as type: T.Type) throws -> T? {
        guard let raw = values[name] else { return nil }
        return try JSONDecoder().decode(type, from: raw)
    }

    /// Writers cannot attach arbitrary fields, authorization settings or raw recordings.
    public mutating func setGroup<T: Encodable>(_ name: String, value: T,
                                               includeProfile: Bool = false) throws {
        guard Self.groupNames.contains(name), name != Self.profile || includeProfile else {
            throw ReviewDataError.invalidEntry
        }
        let bytes = try JSONEncoder().encode(value)
        guard bytes.count <= Self.maximumBytes else { throw ReviewDataError.fileTooLarge }
        let object = try JSONSerialization.jsonObject(with: bytes, options: [.fragmentsAllowed])
        guard Rules.valid(name, object) else { throw ReviewDataError.invalidGroup(name) }
        if name == Self.profile, var fields = object as? Object {
            fields["remember"] = true
            values[name] = try Self.encode(fields)
        } else {
            values[name] = try Self.encode(object)
        }
    }

    public func deck() throws -> ReviewDeck {
        try group(Self.flashcards, as: ReviewDeck.self) ?? ReviewDeck()
    }

    public mutating func updateDeck(_ deck: ReviewDeck) throws {
        try setGroup(Self.flashcards, value: deck)
    }

    public mutating func gradeSentence(id: String, _ grade: ReviewGrade, nowMS: Double) throws {
        let saved = try group("speakly-stars", as: [String].self) ?? []
        guard saved.contains(id) else { throw ReviewDataError.invalidEntry }
        var schedule = try group("speakly-review", as: [String: ReviewInterval].self) ?? [:]
        schedule[id] = try ReviewInterval.next(.sentence, grade: grade, previous: schedule[id], nowMS: nowMS)
        try setGroup("speakly-review", value: schedule)
    }

    static func readCardFile(_ bytes: Data) throws -> ReviewDeck {
        guard bytes.count <= cardFileMaximumBytes else { throw ReviewDataError.fileTooLarge }
        guard var file = try JSONSerialization.jsonObject(with: bytes) as? Object,
              file.removeValue(forKey: "format") as? String == "speakly-cards-1" else {
            throw ReviewDataError.invalidDocument
        }
        if file["schedule"] == nil { file["schedule"] = Object() }
        // Invalid schedules are rejected (never silently discarded or used to overwrite progress).
        guard Rules.valid(flashcards, file) else { throw ReviewDataError.invalidGroup(flashcards) }
        return try JSONDecoder().decode(ReviewDeck.self, from: encode(file))
    }
}

/// Pinned to src/backup.js at web v60. Strict nested shapes reject accidental extra fields.
/// JSON booleans and numbers can bridge to each other via NSNumber; inspect the CF type first.
private enum WebBackupRules {
    typealias Object = [String: Any]
    typealias Rule = (Any) -> Bool

    static func id(_ value: Any) -> Bool {
        guard let string = value as? String else { return false }
        return !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !["__proto__", "prototype", "constructor"].contains(string)
    }

    static func nonempty(_ value: Any) -> Bool {
        guard let string = value as? String else { return false }
        return !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func regex(_ pattern: String) -> Rule {
        { value in
            guard let string = value as? String else { return false }
            return string.range(of: pattern, options: .regularExpression) == string.startIndex..<string.endIndex
        }
    }

    static func text(_ value: Any) -> Bool { value is String }
    static func bool(_ value: Any) -> Bool {
        guard let n = value as? NSNumber else { return false }
        return CFGetTypeID(n) == CFBooleanGetTypeID()
    }

    static func number(_ value: Any) -> Double? {
        guard let n = value as? NSNumber, !bool(n), n.doubleValue.isFinite else { return nil }
        return n.doubleValue
    }

    static func integer(_ low: Int, _ high: Int = 9_007_199_254_740_991) -> Rule {
        { value in
            guard let n = number(value) else { return false }
            return n >= Double(low) && n <= Double(high) && n.rounded() == n
        }
    }

    static func list(_ item: @escaping Rule) -> Rule {
        { ($0 as? [Any])?.allSatisfy(item) == true }
    }

    static func map(_ key: @escaping Rule, _ item: @escaping Rule) -> Rule {
        { object in
            guard let fields = object as? Object else { return false }
            return fields.allSatisfy { key($0.key) && item($0.value) }
        }
    }

    static func fields(_ required: [String: Rule], optional: [String: Rule] = [:]) -> Rule {
        { object in
            guard let values = object as? Object,
                  required.keys.allSatisfy({ values[$0] != nil }) else { return false }
            return values.allSatisfy { field in
                guard let rule = required[field.key] ?? optional[field.key] else { return false }
                return rule(field.value)
            }
        }
    }

    static func oneOf(_ choices: String...) -> Rule {
        { value in (value as? String).map { choices.contains($0) } ?? false }
    }

    static func limited(_ count: Int) -> Rule {
        { value in
            guard let string = value as? String else { return false }
            return string.utf16.count <= count
        }
    }

    static func sentence(_ value: Any) -> Bool {
        // Web v60 has 22 eight-line topics. A remote ID is opaque and may be offline.
        regex(#"^(?:(?:[0-9]|1[0-9]|2[01])-[0-7]|topic:[a-z0-9][a-z0-9_-]{0,119}:(?:0|[1-9][0-9]?))$"#)(value)
    }

    static func day(_ value: Any) -> Bool { regex(#"^[0-9]{4}-[0-9]{2}-[0-9]{2}$"#)(value) }

    static func schedule(_ maxDays: Int) -> Rule {
        fields(["days": integer(0, maxDays), "dueAt": { value in
            guard let n = number(value) else { return false }
            return n >= 0 && n < 8.64e15
        }])
    }

    static func routine(_ lastStep: Int) -> Rule {
        fields(["id": id, "step": integer(0, lastStep)],
               optional: ["hints": integer(0, 3), "heard": bool, "revealedFor": day])
    }

    static func valid(_ name: String, _ value: Any) -> Bool {
        switch name {
        case "speakly-stats":
            let days = map(regex(#"^[0-9]{4}-[0-9]{1,2}-[0-9]{1,2}$"#), integer(0))
            return fields(["days": days, "done": list(sentence)])(value)
        case "speakly-stars":
            return list(sentence)(value)
        case "speakly-rate":
            guard let rate = number(value) else { return false }
            return [0.5, 0.75, 1, 1.25].contains(rate)
        case "speakly-dictation":
            return list(fields(["score": integer(0, 100), "dialogue": bool]))(value)
        case "speakly-dictation-mistakes":
            return list(fields(["key": id, "wordIndexes": list(integer(0))]))(value)
        case "speakly-review":
            return map(sentence, schedule(180))(value)
        case "speakly-five-minute":
            return fields(["reviews": map(id, day)], optional: [
                "active": { $0 is NSNull || routine(4)($0) },
                "paused": list(routine(3)), "intervals": map(id, integer(1, 30)),
            ])(value)
        case "speakly-drills":
            return list(id)(value)
        case "speakly-library-filters":
            return fields([:], optional: [
                "category": text, "type": oneOf("", "audio", "text"),
                "level": oneOf("", "A1", "A2", "B1", "B2"), "query": text, "unfinished": bool,
            ])(value)
        case "speakly-flashcards":
            let card = fields(["id": id, "front": nonempty, "back": nonempty],
                              optional: ["example": text, "source": text])
            guard fields(["cards": list(card), "schedule": map(id, schedule(120))])(value),
                  let deck = value as? [String: Any],
                  let cards = deck["cards"] as? [[String: Any]] else { return false }
            // An incoming user card can never shadow a starter. Repeated
            // IDs would make the schedule ambiguous and invalidate Review.
            var seen = Set<String>()
            return cards.allSatisfy { entry in
                guard let key = entry["id"] as? String else { return false }
                return !key.hasPrefix("starter-") && seen.insert(key).inserted
            }
        case "speakly-interview-profile":
            return fields([:], optional: [
                "trackId": { id($0) && regex(#"^[a-z0-9][a-z0-9_-]{0,119}$"#)($0) },
                "level": oneOf("Mới đi làm", "Có kinh nghiệm", "Quản lý"),
                "currentJob": limited(240), "title": limited(90),
                "preferences": limited(800), "job": limited(1_600),
                "size": { number($0) == 3 || number($0) == 6 },
                "remember": { bool($0) && ($0 as? Bool) == true },
            ])(value)
        default:
            return false
        }
    }
}
