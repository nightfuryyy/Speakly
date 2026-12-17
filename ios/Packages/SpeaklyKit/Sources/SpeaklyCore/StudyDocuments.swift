import Foundation

public enum StudyDocumentIssue: Error, Equatable, Sendable {
    case unsupported, malformed, tooLarge, unsafeSource, invalidAudio, stale, storage
}

public enum StudyFormat: String, Sendable, CaseIterable { case all, audio, text }
public enum StudyMode: String, Sendable, CaseIterable { case shadow, answer, dictation }

public struct StudyLesson: Identifiable, Sendable {
    public let id: String
    public let title, question, text, tip, phrase, meaning, category, level, source: String
    public let mp3: Data?
    // Preserve approved links only as metadata. No automatic request or link opening.
    private let origin: String?

    public func card(_ mode: StudyMode) -> LearningCard {
        LearningCard(id: "document:\(id):\(mode.rawValue)", text: mode == .answer ? question : text,
                     vi: nil, ipa: nil, tip: nil, level: level,
                     phrase: phrase, meaning: meaning, gap: nil, starter: nil,
                     answer: nil, recall: nil, goal: nil)
    }

    fileprivate static func identity(_ fields: [String]) -> String {
        // JSON.stringify([title, question, text]) in Study.jsx; notably, slash
        // is not escaped, CR/LF are, and FNV-1a consumes UTF-16 code units.
        func quote(_ field: String) -> String {
            var output = "\""
            for scalar in field.unicodeScalars {
                switch scalar.value {
                case 8: output += "\\b"
                case 9: output += "\\t"
                case 10: output += "\\n"
                case 12: output += "\\f"
                case 13: output += "\\r"
                case 34: output += "\\\""
                case 92: output += "\\\\"
                case 0...31: output += String(format: "\\u%04x", scalar.value)
                default: output.unicodeScalars.append(scalar)
                }
            }
            return output + "\""
        }
        return "[" + fields.map(quote).joined(separator: ",") + "]"
    }

    private static func audio(_ value: String) throws -> Data {
        let header = "data:audio/mpeg;base64,"
        guard value.hasPrefix(header),
              let data = Data(base64Encoded: String(value.dropFirst(header.count))), data.count >= 12,
              data.starts(with: "ID3".utf8) || (data[0] == 0xff && data[1] & 0xe6 == 0xe2)
        else { throw StudyDocumentIssue.invalidAudio }
        return data
    }

    fileprivate init(_ row: [String: Any], index: Int) throws {
        func required(_ name: String) throws -> String {
            guard let value = row[name] as? String, value.utf16.count <= 1_800,
                  !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { throw StudyDocumentIssue.malformed }
            return value
        }
        func optional(_ name: String) throws -> String? {
            if let input = row[name], !(input is NSNull) {
                guard let string = input as? String else { throw StudyDocumentIssue.malformed }
                return string.isEmpty ? nil : string
            }
            return nil
        }
        title = try required("title")
        question = try required("question")
        text = try required("text")
        tip = try required("tip")
        phrase = try required("phrase")
        meaning = try required("meaning")
        category = row["category"] as? String ?? "Công việc"
        source = row["source"] as? String ?? ""
        let rawLevel = row["level"] as? String ?? ""
        level = ["A1", "A2", "B1", "B2"].contains(rawLevel) ? rawLevel : "B1"
        guard category.utf16.count <= 1_800, source.utf16.count <= 1_800
        else { throw StudyDocumentIssue.malformed }
        origin = try optional("url")
        if let link = origin {
            guard link.utf16.count <= 4_096,
                  link.hasPrefix("https://drive.google.com/") || link.hasPrefix("https://docs.google.com/"),
                  let parts = URLComponents(string: link), parts.scheme == "https",
                  ["drive.google.com", "docs.google.com"].contains(parts.host ?? ""),
                  parts.user == nil, parts.password == nil, parts.port == nil
            else { throw StudyDocumentIssue.unsafeSource }
        }
        if let embedded = try optional("audio") { mp3 = try Self.audio(embedded) }
        else { mp3 = nil }
        let key = Self.identity([title, question, text])
        let hash = key.utf16.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        id = "item-\(String(hash, radix: 36))-\(index)"
    }

    fileprivate func wireRow() -> [String: String] {
        var value = ["title": title, "question": question, "text": text, "tip": tip, "phrase": phrase,
                     "meaning": meaning, "category": category, "level": level, "source": source]
        if let origin { value["url"] = origin }
        if let mp3 { value["audio"] = "data:audio/mpeg;base64," + mp3.base64EncodedString() }
        return value
    }
}

public struct StudyPack: Identifiable, Sendable {
    public static let limit = 16_000_000
    public let id = UUID()
    public let lessons: [StudyLesson]
    public let repeated: Int
    public var audioCount: Int { lessons.filter { $0.mp3 != nil }.count }
    public var ids: Set<String> { Set(lessons.map(\.id)) }

    public init(data: Data) throws {
        guard data.count <= Self.limit else { throw StudyDocumentIssue.tooLarge }
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["format"] as? String == "speakly-study-1" else { throw StudyDocumentIssue.unsupported }
        guard let rows = root["lessons"] as? [[String: Any]], (1...100).contains(rows.count) else {
            throw StudyDocumentIssue.malformed
        }
        var seen = Set<String>()
        var output = [StudyLesson]()
        for (index, row) in rows.enumerated() {
            try Task.checkCancellation()
            let lesson = try StudyLesson(row, index: index)
            seen.insert(StudyLesson.identity([lesson.title, lesson.question, lesson.text]))
            output.append(lesson)
        }
        lessons = output
        repeated = output.count - seen.count
    }

    // Project known fields only. Drop all unrecognized keys, stale done lists
    // and paths supplied by the input document before it can be retained.
    public func normalizedData() throws -> Data {
        let projected: [String: Any] = ["format": "speakly-study-1", "lessons": lessons.map { $0.wireRow() }]
        let data = try JSONSerialization.data(withJSONObject: projected, options: [.withoutEscapingSlashes, .sortedKeys])
        guard data.count <= Self.limit else { throw StudyDocumentIssue.tooLarge }
        return data
    }

    public func matching(_ filters: StudyFilters, done: Set<String>) -> [StudyLesson] {
        let availableCategory = lessons.contains { $0.category == filters.category }
        let availableLevel = lessons.contains { $0.level == filters.level }
        let term = StudyFilters.fold(filters.query)
        return lessons.filter { item in
            guard filters.category.isEmpty || !availableCategory || item.category == filters.category,
                  filters.level.isEmpty || !availableLevel || item.level == filters.level,
                  !filters.unfinished || !done.contains(item.id),
                  filters.type == .all || (filters.type == .audio) == (item.mp3 != nil)
            else { return false }
            if term.isEmpty { return true }
            let body = [item.title, item.source, item.question, item.text, item.phrase, item.meaning]
            return StudyFilters.fold(body.joined(separator: " ")).contains(term)
        }
    }
}

public struct StudyFilters: Sendable {
    public var query = ""
    public var type = StudyFormat.all
    public var level = ""
    public var category = ""
    public var unfinished = false
    public init() {}
    static func fold(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .folding(options: .diacriticInsensitive, locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d")
    }
}

public struct StudyDocumentSnapshot: Sendable {
    public let pack: StudyPack
    public let revision: UUID
    public let done: Set<String>
    public init(pack: StudyPack, revision: UUID, done: Set<String>) {
        self.pack = pack
        self.revision = revision
        self.done = done.intersection(pack.ids)
    }
}

public protocol StudyDocumentStore: Sendable {
    func preview(file: URL) async throws -> StudyPack
    func saved() async throws -> StudyDocumentSnapshot?
    func retain(_ pack: StudyPack, expected: UUID?) async throws -> StudyDocumentSnapshot
    func complete(_ id: String, expected: UUID) async throws -> Set<String>
    func remove(expected: UUID) async throws
}
