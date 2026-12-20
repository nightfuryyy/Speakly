import CoreFoundation
import Foundation

/// Public Worker dialogues carry a film ID, not the film's display text.
/// Resolve against an actual loaded parent, never against a remote sort slot.
public struct PublicDialogue: Sendable, Identifiable {
    public let id: String
    public let parentID: String
    public let start: Double
    public let lines: [String]

    public func lesson(in films: [MediaLibrary.Film]) -> MediaLibrary.Dialogue {
        let film = films.first { $0.id == parentID }
        return MediaLibrary.Dialogue(id: id, filmID: parentID, title: film?.title ?? "Public dialogue",
                                     start: start, lines: lines)
    }
}

enum PublicMediaAdapter {
    private typealias Object = CurriculumPage.Record

    private static func number(_ raw: Any?) throws -> Double {
        guard let value = raw as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID(),
              value.doubleValue.isFinite, (0...86_400).contains(value.doubleValue)
        else { throw PublicCurriculumError.invalidPage }
        return value.doubleValue
    }

    /// Link metadata is only shown on an explicit system-browser handoff. It is
    /// never a player source, an in-app WebView, or followed by the catalog client.
    private static func link(_ raw: Any?) throws -> URL {
        guard let value = raw as? String, value.utf8.count <= 2_048,
              !value.contains("\\"), !value.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }),
              let url = URL(string: value), MediaLibrary.permitsExternalLink(url),
              !url.path.isEmpty, url.path.hasPrefix("/")
        else { throw PublicCurriculumError.invalidPage }
        return url
    }

    /// Validate the relative media field as part of the public wire shape,
    /// then discard it. An MP3 or its licensing is not part of native playback.
    private static func media(_ raw: Any?, basename: Bool = false) throws {
        let value = raw as? String
        let pattern = basename ? #"^[A-Za-z0-9_-]+\.mp3$"# : #"^/audio/(?:[A-Za-z0-9_-]+/)*[A-Za-z0-9_-]+\.mp3$"#
        guard let value, value.utf8.count <= 240, !value.contains(where: { $0.isWhitespace }),
              value.range(of: pattern, options: .regularExpression) != nil
        else { throw PublicCurriculumError.invalidPage }
    }

    static func project(_ kind: CurriculumKind, id: String, item: CurriculumPage.Record)
        throws -> CurriculumAdapter.Projection {
        let localID = "public:" + id
        switch kind {
        case .film: return try .film(film(localID, item))
        case .dialogue: return try .dialogue(dialogue(localID, item))
        case .song: return try .song(song(localID, item))
        case .watch: return try .watch(watch(localID, item))
        default: throw PublicCurriculumError.unsupported
        }
    }

    private static func film(_ id: String, _ item: Object) throws -> MediaLibrary.Film {
        let title = try CurriculumAdapter.text(item["title"], limit: 240)
        let credit = try CurriculumAdapter.text(item["credit"])
        _ = try CurriculumAdapter.text(item["sourceLabel"], limit: 240)
        let licenseName = try CurriculumAdapter.text(item["license"], limit: 240)
        let license = try link(item["licenseUrl"])
        if let release = item["releaseUrl"], !(release is NSNull) { _ = try link(release) }
        let source = try link(item["source"])
        let rows: [Object] = try CurriculumAdapter.list(item["cues"])
        guard let year = CurriculumPage.number(item["year"], to: 2100), year >= 1888
        else { throw PublicCurriculumError.invalidPage }
        let cues = try rows.enumerated().map { index, row in
            try media(row["url"])
            let start = try number(row["start"])
            let end = try number(row["end"])
            _ = try number(row["origin"])
            let words: [Object] = try CurriculumAdapter.list(row["words"])
            let phrase: [Any] = try CurriculumAdapter.list(row["phrase"], min: 2, max: 2)
            guard end > start, let first = CurriculumPage.number(phrase[0], to: words.count - 1),
                  let last = CurriculumPage.number(phrase[1], to: words.count - 1), first <= last
            else { throw PublicCurriculumError.invalidPage }
            for word in words {
                _ = try CurriculumAdapter.text(word["word"], limit: 200)
                guard try number(word["start"]) <= number(word["end"])
                else { throw PublicCurriculumError.invalidPage }
            }
            return try MediaLibrary.Film.Cue(id: id + ":cue:" + String(index),
                                             text: CurriculumAdapter.text(row["text"]),
                                             vi: CurriculumAdapter.text(row["vi"]), start: start, end: end, phrase: [first, last])
        }
        return MediaLibrary.Film(id: id, title: title, credit: credit, year: year, source: source, cues: cues,
                                 license: license, licenseName: licenseName)
    }

    private static func dialogue(_ id: String, _ item: Object) throws -> PublicDialogue {
        // The current Worker publishes filmId (not the web's positional offline index).
        guard let parent = item["filmId"] as? String, CurriculumKind.film.validID(parent)
        else { throw PublicCurriculumError.invalidPage }
        try media(item["url"])
        let rows: [String] = try CurriculumAdapter.list(item["lines"], min: 2, max: 12)
        let lines = try rows.map { try CurriculumAdapter.text($0, limit: 400) }
        guard MediaDictation.supports(lines), lines.joined(separator: "\n").utf8.count <= MediaDictation.maximumAnswerBytes
        else { throw PublicCurriculumError.overLimit }
        return try PublicDialogue(id: id, parentID: "public:" + parent, start: number(item["start"]), lines: lines)
    }

    private static func song(_ id: String, _ item: Object) throws -> MediaLibrary.Song {
        let title = try CurriculumAdapter.text(item["title"], limit: 240)
        let level = try CurriculumAdapter.text(item["level"], limit: 36)
        _ = try CurriculumAdapter.text(item["topic"], limit: 240)
        let prompt = try CurriculumAdapter.text(item["promptVI"])
        func lyrics(_ key: String) throws -> [MediaLibrary.Song.Lyric] {
            let rows: [Object] = try CurriculumAdapter.list(item[key], max: 24)
            return try rows.map {
                try .init(en: CurriculumAdapter.text($0["en"], limit: 400), vi: CurriculumAdapter.text($0["vi"], limit: 400))
            }
        }
        let lines = try lyrics("lines")
        let phrases = try lyrics("phrases")
        let rows: [Object] = try CurriculumAdapter.list(item["cloze"], max: 24)
        let questions = try rows.map { row in
            let answer = try CurriculumAdapter.text(row["answer"], limit: 160)
            let raw: [String] = try CurriculumAdapter.list(row["choices"], max: 8)
            let choices = try raw.map { try CurriculumAdapter.text($0, limit: 160) }
            guard let index = CurriculumPage.number(row["lineIndex"], to: lines.count - 1),
                  lines[index].en.contains(answer), Set(choices).count == choices.count,
                  choices.contains(answer) else { throw PublicCurriculumError.invalidPage }
            return MediaLibrary.Song.Question(lineIndex: index, answer: answer, choices: choices)
        }
        guard Set(questions.map(\.lineIndex)).count == questions.count
        else { throw PublicCurriculumError.invalidPage }
        var melody: MediaMelody?
        var source: URL?, licence: URL?, credit: String?
        if let value = item["audio"], !(value is NSNull) {
            guard let audio = value as? Object else { throw PublicCurriculumError.invalidPage }
            try media(audio["file"], basename: true)
            source = try link(audio["source"])
            licence = try link(audio["licenseUrl"])
            credit = try CurriculumAdapter.text(audio["credit"])
            let raw: [Any] = try CurriculumAdapter.list(audio["starts"], min: lines.count, max: lines.count)
            let starts = try raw.map { try number($0) }
            guard starts.first == 0, zip(starts, starts.dropFirst()).allSatisfy({ $0.0 < $0.1 })
            else { throw PublicCurriculumError.invalidPage }
        } else {
            guard let bpm = CurriculumPage.number(item["bpm"], to: 180)
            else { throw PublicCurriculumError.invalidPage }
            let raw: [[Any]] = try CurriculumAdapter.list(item["melody"], min: lines.count, max: lines.count)
            let score = try raw.map { row in
                try row.map { pitch in
                    guard let value = CurriculumPage.number(pitch, to: 100)
                    else { throw PublicCurriculumError.invalidPage }
                    return value
                }
            }
            let bounded = MediaMelody(bpm: bpm, rows: score)
            guard bounded.isValid else { throw PublicCurriculumError.invalidPage }
            melody = bounded
        }
        return MediaLibrary.Song(id: id, title: title, level: level, promptVI: prompt, promptEN: prompt,
                                 lines: lines, phrases: phrases, cloze: questions,
                                 source: source, license: licence, credit: credit, melody: melody)
    }

    private static func watch(_ id: String, _ item: Object) throws -> MediaLibrary.Watch {
        func field(_ key: String) throws -> String { try CurriculumAdapter.text(item[key]) }
        let kind = try field("kind")
        guard ["film", "lesson"].contains(kind) else { throw PublicCurriculumError.invalidPage }
        return try MediaLibrary.Watch(id: id, level: field("level"), kind: kind, source: field("source"),
                                      title: field("title"), situation: field("situation"), task: field("task"),
                                      access: field("access"), url: link(item["url"]))
    }
}

public extension MediaLibrary {
    static func isPublic(_ id: String) -> Bool { id.hasPrefix("public:") }

    /// A live lens, not a bundle, file import, or network URL resolver. Keep
    /// every bundled exercise available for offline practice and for prior
    /// source-bound review/SRS records. New public records have disjoint IDs.
    func preferringPublic(_ downloads: [PublicCurriculum]) -> MediaLibrary {
        guard !downloads.isEmpty else { return self }
        let publicFilms = downloads.first { $0.kind == .film }?.films ?? []
        let publicDialogues = (downloads.first { $0.kind == .dialogue }?.dialogues ?? []).map { $0.lesson(in: publicFilms) }
        let publicSongs = downloads.first { $0.kind == .song }?.songs ?? []
        let publicWatch = downloads.first { $0.kind == .watch }?.watch ?? []
        return MediaLibrary(schema: schema, notice: notice, films: publicFilms + films,
                            songs: publicSongs + songs, dialogues: publicDialogues + dialogues, watch: publicWatch + watch)
    }
}
