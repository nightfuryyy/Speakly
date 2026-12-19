import Foundation

/// A navigation value containing no file paths, subtitle text or bookmarks.
public struct MediaShelfPosition: Hashable, Sendable {
    public let sourceID: UUID
    public let line: Int
    public let youtube: Bool
    public init(sourceID: UUID, line: Int, youtube: Bool) {
        self.sourceID = sourceID; self.line = line; self.youtube = youtube
    }
}

public struct MediaShelfHit: Identifiable, Sendable {
    public let id: MediaShelfPosition
    public let title, text: String
}

/// ReviewCard's existing source string is preserved across export/import. Never open an arbitrary URL.
public enum MediaCardOrigin: Hashable, Sendable {
    case film(String), saved(MediaShelfPosition)

    public var encoded: String {
        switch self {
        case .film(let cue): return "speakly-film/" + cue
        case .saved(let item):
            return "speakly-media/" + (item.youtube ? "v/" : "f/") + item.sourceID.uuidString + "/" + String(item.line)
        }
    }

    public init?(_ raw: String?) {
        guard let raw, raw.utf8.count <= 140 else { return nil }
        let parts = raw.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        if parts.count == 2, parts[0] == "speakly-film", parts[1].hasPrefix("films:"),
           parts[1].utf8.count < 80 {
            let digits = parts[1].dropFirst(6).split(separator: "-", omittingEmptySubsequences: false)
            guard digits.count == 2, digits.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { (48...57).contains($0) } })
            else { return nil }
            self = .film(parts[1])
        } else if parts.count == 4, parts[0] == "speakly-media", ["v", "f"].contains(parts[1]),
                  let id = UUID(uuidString: parts[2]), let line = Int(parts[3]), String(line) == parts[3],
                  (0..<10_000).contains(line) {
            self = .saved(MediaShelfPosition(sourceID: id, line: line, youtube: parts[1] == "v"))
        } else { return nil }
    }
}

/// Explicitly saved subtitle cues only. Learner answers, recordings and transcripts never enter the shelf.
public struct MediaShelfSource: Identifiable, Codable, Sendable {
    public struct Line: Codable, Equatable, Sendable {
        public let start, end: Double
        public let text: String
        public init(_ cue: LocalTrack.Cue) { start = cue.start; end = cue.end; text = cue.text }
    }
    public let id: UUID
    public let title: String
    public let videoID, mediaDigest: String?
    public let mediaBookmark, subtitlesBookmark: Data?
    public let lines: [Line]
    public let selection, offset: Int
    public let join: Bool

    public init(id: UUID, title: String, videoID: String? = nil, media: Data? = nil, subtitles: Data? = nil,
                mediaDigest: String? = nil, cues: [LocalTrack.Cue], selection: Int, offset: Int, join: Bool = false) throws {
        self.id = id; self.title = String(title.prefix(120)); self.videoID = videoID
        self.mediaDigest = mediaDigest
        mediaBookmark = media; subtitlesBookmark = subtitles; lines = cues.map(Line.init)
        self.selection = selection; self.offset = offset; self.join = join
        try validate()
    }

    func validate() throws {
        guard !title.isEmpty, title.utf8.count <= 1024, !lines.isEmpty, lines.count <= 10_000,
              lines.indices.contains(selection), (-100...100).contains(offset) else { throw LocalTrackError.invalidFile }
        if let videoID {
            guard YouTubeClip(videoID)?.id == videoID, mediaBookmark == nil, subtitlesBookmark == nil, mediaDigest == nil else {
                throw LocalTrackError.invalidFile
            }
        } else {
            guard let mediaBookmark, let subtitlesBookmark, let mediaDigest, mediaDigest.utf8.count == 64,
                  mediaDigest.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
                  (1...65_536).contains(mediaBookmark.count), (1...65_536).contains(subtitlesBookmark.count)
            else { throw LocalTrackError.invalidFile }
        }
        var prior = -Double.infinity
        for line in lines {
            guard line.start.isFinite, line.end.isFinite, line.start >= prior, line.start >= 0, line.end > line.start,
                  line.end <= 86_400, !line.text.isEmpty, line.text.utf8.count <= 3_100 else {
                throw LocalTrackError.invalidFile
            }
            prior = line.start
        }
    }

    /// Refuse to open an unrelated subtitle revision at the same numerical position.
    public func match(_ index: Int, in cues: [LocalTrack.Cue]) -> Int? {
        guard lines.indices.contains(index) else { return nil }
        let line = lines[index]
        return cues.firstIndex { $0.start == line.start && $0.end == line.end && $0.text == line.text }
    }

    public func restoredLine(_ index: Int, in track: LocalTrack, mediaDigest: String?) -> Int? {
        guard videoID == nil, let mediaDigest, self.mediaDigest == mediaDigest else { return nil }
        return match(index, in: track.cues)
    }

    public func matches(_ search: String, limit: Int = 15) -> [Int] {
        guard limit > 0 else { return [] }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if query.isEmpty || title.localizedCaseInsensitiveContains(query) { return [selection] }
        return Array(lines.indices.lazy.filter { self.lines[$0].text.localizedCaseInsensitiveContains(query) }.prefix(limit))
    }
}

public actor MediaShelf {
    public static let shared: MediaShelf = {
        var root = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        #if DEBUG && os(iOS) && targetEnvironment(simulator)
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-uiTesting"), let idx = args.firstIndex(of: "-fixtureRun"), args.indices.contains(idx + 1),
           let run = UUID(uuidString: args[idx + 1]) {
            root = URL.temporaryDirectory.appendingPathComponent("speakly-ui-media-fixture-" + run.uuidString, isDirectory: true)
        }
        #endif
        return MediaShelf(directory: root.appendingPathComponent("SpeaklySavedMedia-v1", isDirectory: true))
    }()
    private let directory: URL
    private let limit = 12 * 1024 * 1024
    public init(directory: URL) { self.directory = directory }
    private var file: URL { directory.appendingPathComponent("sources.json", isDirectory: false) }

    public func all() throws -> [MediaShelfSource] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let properties = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard properties.isRegularFile == true, properties.isSymbolicLink != true, let size = properties.fileSize,
              size <= limit else { throw LocalTrackError.size }
        let raw = try Data(contentsOf: file)
        guard raw.count <= limit else { throw LocalTrackError.size }
        let values = try JSONDecoder().decode([MediaShelfSource].self, from: raw)
        guard values.count <= 30, Set(values.map(\.id)).count == values.count else { throw LocalTrackError.invalidFile }
        for source in values { try source.validate() }
        return values
    }

    public func resolve(_ position: MediaShelfPosition) throws -> MediaShelfSource {
        guard let source = try all().first(where: { $0.id == position.sourceID }),
              (source.videoID != nil) == position.youtube,
              source.lines.indices.contains(position.line) else { throw LocalTrackError.invalidFile }
        return source
    }

    /// Search validated saves off the main actor. No iCloud, DNS or document-provider activity.
    public func search(_ query: String, limit: Int = 100) throws -> [MediaShelfHit] {
        guard limit > 0 else { return [] }
        var hits: [MediaShelfHit] = []
        for source in try all() {
            try Task.checkCancellation()
            for line in source.matches(query, limit: min(1000, limit) - hits.count) {
                hits.append(MediaShelfHit(id: .init(sourceID: source.id, line: line, youtube: source.videoID != nil),
                    title: source.title, text: source.lines[line].text))
            }
            if hits.count >= min(1000, limit) { break }
        }
        return hits
    }

    public func save(_ source: MediaShelfSource) throws {
        try source.validate()
        var values = try all().filter { $0.id != source.id }
        guard values.count < 30 else { throw LocalTrackError.size }
        values.insert(source, at: 0)
        try write(values)
    }

    public func remove(_ id: UUID) throws {
        let values = try all()
        guard values.contains(where: { $0.id == id }) else { return }
        try write(values.filter { $0.id != id })
    }

    private func write(_ values: [MediaShelfSource]) throws {
        let bytes = try JSONEncoder().encode(values)
        guard bytes.count <= limit else { throw LocalTrackError.size }
        var folder = directory
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let attributes = try folder.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        guard attributes.isDirectory == true, attributes.isSymbolicLink != true else { throw LocalTrackError.invalidFile }
        #if os(iOS)
        var metadata = URLResourceValues(); metadata.isExcludedFromBackup = true
        try folder.setResourceValues(metadata)
        try bytes.write(to: file, options: [.atomic, .completeFileProtection])
        #else
        try bytes.write(to: file, options: .atomic)
        #endif
    }
}
