import Foundation

/// Frozen public text projection only. No runtime URL building from a file picker or credential.
public struct MediaLibrary: Decodable, Sendable {
    public struct Film: Decodable, Identifiable, Sendable {
        public struct Cue: Decodable, Identifiable, Sendable {
            public let id, text, vi: String
            public let start, end: Double
            public var phrase: [Int]? = nil
        }
        public let id, title, credit: String
        public let year: Int
        public let source: URL
        public let cues: [Cue]
        public var license: URL? = nil
        public var licenseName: String? = nil
    }
    public struct Dialogue: Decodable, Identifiable, Sendable {
        public let id, filmID, title: String
        public let start: Double
        public let lines: [String]

        public init(id: String, filmID: String, title: String, start: Double, lines: [String]) {
            self.id = id
            self.filmID = filmID
            self.title = title
            self.start = start
            self.lines = lines
        }
    }
    public struct Song: Decodable, Identifiable, Sendable {
        public struct Lyric: Decodable, Sendable {
            public let en, vi: String
        }
        public struct Question: Decodable, Sendable {
            public let lineIndex: Int
            public let answer: String
            public let choices: [String]
        }
        public let id, title, level, promptVI, promptEN: String
        public let lines, phrases: [Lyric]
        public let cloze: [Question]
        public let source, license: URL?
        public let credit: String?
        public let melody: MediaMelody?
    }
    public struct Watch: Decodable, Identifiable, Sendable {
        public let id, level, kind, source, title, situation, task, access: String
        public let url: URL
        public func matches(_ selection: String) -> Bool {
            selection == "all" || selection == level || selection == kind
                || (selection == "B1–B2" && ["B1", "B2"].contains(level))
        }
    }

    public let schema: Int
    public let notice: String
    public let films: [Film]
    public let songs: [Song]
    public let dialogues: [Dialogue]
    public let watch: [Watch]

    public static func permitsExternalLink(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased() else { return false }
        return url.scheme == "https" && url.port == nil && url.query == nil
            && url.user == nil && url.password == nil
            && ["learnenglish.britishcouncil.org", "learnenglishteens.britishcouncil.org",
                "learnenglishkids.britishcouncil.org", "www.newyorker.com", "archive.org",
                "durian.blender.org", "mango.blender.org", "studio.blender.org",
                "commons.wikimedia.org", "creativecommons.org"].contains(host)
    }

    public static func decode(_ bytes: Data) throws -> Self {
        guard bytes.count <= 256 * 1024 else { throw PracticeError.content }
        let value = try JSONDecoder().decode(Self.self, from: bytes)
        let films = value.films
        let cues = films.flatMap(\.cues)
        let filmIDs = Set(films.map(\.id))
        var ids = films.map(\.id)
        ids += cues.map(\.id)
        ids += value.songs.map(\.id)
        ids += value.dialogues.map(\.id)
        ids += value.watch.map(\.id)
        guard value.schema == 1, !value.notice.isEmpty, Set(ids).count == ids.count,
              !ids.contains(""), films.count == 8, cues.count == 78,
              value.dialogues.count == 24, value.watch.count == 24, value.songs.count == 6,
              value.watch.allSatisfy({ permitsExternalLink($0.url) && !$0.task.isEmpty }),
              films.allSatisfy({ permitsExternalLink($0.source) && !$0.cues.isEmpty && !$0.credit.isEmpty }),
              cues.allSatisfy({ $0.start >= 0 && $0.start < $0.end && !$0.text.isEmpty && !$0.vi.isEmpty }),
              value.dialogues.allSatisfy({ filmIDs.contains($0.filmID) && $0.lines.count >= 2
                  && $0.lines.allSatisfy({ !$0.isEmpty }) }) else { throw PracticeError.content }

        for song in value.songs {
            guard !song.lines.isEmpty, !song.cloze.isEmpty,
                  song.cloze.allSatisfy({ question in
                      song.lines.indices.contains(question.lineIndex)
                          && !question.answer.isEmpty
                          && song.lines[question.lineIndex].en.contains(question.answer)
                          && Set(question.choices).count == question.choices.count
                          && question.choices.contains(question.answer)
                  }) else { throw PracticeError.content }
            if let score = song.melody {
                guard score.isValid, score.rows.count == song.lines.count else { throw PracticeError.content }
            } else {
                guard let original = song.source, let licence = song.license,
                      song.credit?.isEmpty == false, permitsExternalLink(original),
                      permitsExternalLink(licence) else { throw PracticeError.content }
            }
        }
        return value
    }
}

public enum MediaSound: Sendable {
    case speak(String)
    case melody(MediaMelody, line: Int?)
}

@MainActor
public protocol MediaPracticeService: AnyObject {
    func load() async throws -> MediaLibrary
    func play(_ sound: MediaSound, speed: Double) async throws
    func stop()
}

/// A saved-source restore must inspect a candidate before the previous private copy is replaced.
@MainActor
public protocol LocalMediaRestoring: AnyObject {
    func reopen(media: URL, subtitles: URL, source: MediaShelfSource, line: Int) async throws -> (LocalTrack, Int)
}

/// File identity already checked during local import, never sent to a service.
@MainActor
public protocol MediaFileIdentitySource {
    var openedMediaDigest: String? { get }
}

@MainActor
public protocol MediaSpeakingSource {
    /// A fresh, foreground-only recorder. Never an AI or transcription route.
    func makeMediaSpeakingAudio() -> any PronunciationAudio
}

/// Word positions distinguish repeated words and preserve contractions in captions.
public struct MediaPhrase: Sendable {
    public let words: [String]
    public let suggestion: ClosedRange<Int>?

    public init(_ text: String, suggestion: [Int]? = nil) {
        let tokens = text.split(whereSeparator: \.isWhitespace).map(String.init)
        words = tokens
        if let suggestion, suggestion.count == 2, suggestion[0] >= 0,
           suggestion[0] <= suggestion[1], suggestion[1] < tokens.count {
            self.suggestion = suggestion[0]...suggestion[1]
        } else {
            self.suggestion = nil
        }
    }

    public func text(in range: ClosedRange<Int>?) -> String? {
        guard let range, words.indices.contains(range.lowerBound), words.indices.contains(range.upperBound) else { return nil }
        return words[range].joined(separator: " ")
    }
}
