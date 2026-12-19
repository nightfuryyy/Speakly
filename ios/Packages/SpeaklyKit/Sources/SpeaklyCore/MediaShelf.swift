import Foundation

/// A navigation value containing no file paths, subtitle text or bookmarks.
public struct MediaShelfPosition: Hashable, Sendable {
    public let sourceID: UUID
    public let line: Int
    public let youtube: Bool
    public let resumeSelection: Bool
    public let retryEnd, retryOffset, cardOffset: Int?
    public init(sourceID: UUID, line: Int, youtube: Bool, resumeSelection: Bool = false,
                retryEnd: Int? = nil, retryOffset: Int? = nil, cardOffset: Int? = nil) {
        self.sourceID = sourceID; self.line = line; self.youtube = youtube; self.resumeSelection = resumeSelection
        self.retryEnd = retryEnd; self.retryOffset = retryOffset; self.cardOffset = cardOffset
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
            let base = "speakly-media/" + (item.youtube ? "v/" : "f/") + item.sourceID.uuidString + "/" + String(item.line)
            return base + (item.cardOffset.map { "/" + String($0) } ?? "")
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
        } else if (4...5).contains(parts.count), parts[0] == "speakly-media", ["v", "f"].contains(parts[1]),
                  let id = UUID(uuidString: parts[2]), let line = Int(parts[3]), String(line) == parts[3],
                  (0..<10_000).contains(line) {
            var offset: Int?
            if parts.count == 5 {
                guard let value = Int(parts[4]), String(value) == parts[4], (-100...100).contains(value) else { return nil }
                offset = value
            }
            self = .saved(MediaShelfPosition(sourceID: id, line: line, youtube: parts[1] == "v", cardOffset: offset))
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
    /// Exclusive upper cue index of an explicitly saved scene, never inferred for a search result.
    public let sceneEnd: Int?
    public let join: Bool
    fileprivate struct Retry: Codable, Equatable, Sendable {
        let line, offset: Int
        let end: Int?
    }
    // Nil for pre-retry shelf documents. Stores no answer, transcript, score or speech.
    fileprivate var retries: [Retry]?

    public init(id: UUID, title: String, videoID: String? = nil, media: Data? = nil, subtitles: Data? = nil,
                mediaDigest: String? = nil, cues: [LocalTrack.Cue], selection: Int, offset: Int, join: Bool = false, sceneEnd: Int? = nil) throws {
        self.id = id; self.title = String(title.prefix(120)); self.videoID = videoID
        self.mediaDigest = mediaDigest
        mediaBookmark = media; subtitlesBookmark = subtitles; lines = cues.map(Line.init)
        self.selection = selection; self.offset = offset; self.join = join; self.sceneEnd = sceneEnd
        try validate()
    }

    func validate() throws {
        guard !title.isEmpty, title.utf8.count <= 1024, !lines.isEmpty, lines.count <= 10_000,
              lines.indices.contains(selection), (-100...100).contains(offset) else { throw LocalTrackError.invalidFile }
        if let retries {
            guard retries.count <= 64,
                  Set(retries.map { String($0.line) + ":" + String($0.end ?? -1) }).count == retries.count,
                  retries.allSatisfy({ entry in
                      lines.indices.contains(entry.line) && (-100...100).contains(entry.offset)
                        && (entry.end.map { videoID != nil && entry.line < $0 && $0 <= lines.count } ?? true)
                  }) else { throw LocalTrackError.invalidFile }
        }
        if let sceneEnd {
            guard videoID != nil, selection < sceneEnd, sceneEnd <= lines.count else { throw LocalTrackError.invalidFile }
        }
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

    /// Existing cards/retries point into this immutable sequence. A changed source revision must get a fresh UUID.
    public func reusableID(for track: LocalTrack, digest: String) -> UUID? {
        guard videoID == nil, mediaDigest == digest, lines.count == track.cues.count,
              zip(lines, track.cues).allSatisfy({ line, cue in line == Line(cue) }) else { return nil }
        return id
    }

    /// Refuse to open an unrelated subtitle revision at the same numerical position.
    public func match(_ index: Int, in cues: [LocalTrack.Cue]) -> Int? {
        guard lines.indices.contains(index) else { return nil }
        let line = lines[index]
        if cues.indices.contains(index), Line(cues[index]) == line { return index }
        let matches = cues.indices.lazy.filter { Line(cues[$0]) == line }.prefix(2)
        return matches.count == 1 ? matches.first : nil
    }

    /// A revised subtitle file can shift cue indices. A private retry belongs to the saved line, not a row number.
    public func savedIndex(for currentIndex: Int, in track: LocalTrack) -> Int? {
        guard track.cues.indices.contains(currentIndex) else { return nil }
        return index(of: Line(track.cues[currentIndex]), preferring: currentIndex)
    }

    fileprivate func index(of cue: Line, preferring original: Int) -> Int? {
        if lines.indices.contains(original), lines[original] == cue { return original }
        let matches = lines.indices.lazy.filter { self.lines[$0] == cue }.prefix(2)
        return matches.count == 1 ? matches.first : nil
    }

    public func restoredLine(_ index: Int, in track: LocalTrack, mediaDigest: String?) -> Int? {
        guard videoID == nil, let mediaDigest, self.mediaDigest == mediaDigest else { return nil }
        return match(index, in: track.cues)
    }

    public func matches(_ search: String, limit: Int = 15) -> [Int] {
        positions(search, limit: limit).map(\.line)
    }

    public func positions(_ search: String, limit: Int = 15) -> [MediaShelfPosition] {
        guard limit > 0 else { return [] }
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        var result: [MediaShelfPosition] = []
        if query.isEmpty || title.localizedCaseInsensitiveContains(query) {
            result.append(.init(sourceID: id, line: selection, youtube: videoID != nil, resumeSelection: sceneEnd != nil))
        }
        guard !query.isEmpty, result.count < limit else { return result }
        for line in lines.indices where lines[line].text.localizedCaseInsensitiveContains(query) {
            let hit = MediaShelfPosition(sourceID: id, line: line, youtube: videoID != nil)
            if result.first != hit { result.append(hit) }
            if result.count == limit { break }
        }
        return result
    }

}

public actor MediaShelf {
    /// Only an invalidation signal. Never publish a card, file URL, learner answer or caption.
    public static let didChange = Notification.Name("SpeaklyDeviceMediaShelfDidChange")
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
        if FileManager.default.fileExists(atPath: directory.path) {
            let folder = try directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard folder.isDirectory == true, folder.isSymbolicLink != true else { throw LocalTrackError.invalidFile }
        }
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
            for position in source.positions(query, limit: min(1000, limit) - hits.count) {
                hits.append(MediaShelfHit(id: position, title: source.title, text: source.lines[position.line].text))
            }
            if hits.count >= min(1000, limit) { break }
        }
        return hits
    }

    public func save(_ source: MediaShelfSource) throws {
        try source.validate()
        let old = try all()
        var values = old.filter { $0.id != source.id }
        guard values.count < 30 else { throw LocalTrackError.size }
        var next = source
        if let prior = old.first(where: { $0.id == source.id }) {
            guard prior.videoID == source.videoID, prior.mediaDigest == source.mediaDigest, prior.lines == source.lines
                else { throw LocalTrackError.invalidFile }
            next.retries = prior.retries
        }
        values.insert(next, at: 0)
        try write(values)
    }

    public func retryCount() throws -> Int { try all().reduce(0) { $0 + ($1.retries?.count ?? 0) } }

    public func due() throws -> [MediaShelfHit] {
        try all().flatMap { source in
            (source.retries ?? []).map { item in
                let position = MediaShelfPosition(sourceID: source.id, line: item.line, youtube: source.videoID != nil,
                                                  retryEnd: item.end, retryOffset: item.offset)
                return MediaShelfHit(id: position, title: source.title, text: source.lines[item.line].text)
            }
        }
    }

    /// Resolve against the currently persisted document, not a parser index or an earlier view's snapshot.
    public func recordLocal(sourceID: UUID, digest: String, cue: LocalTrack.Cue, preferredIndex: Int,
                            exact: Bool, offset: Int) throws {
        var values = try all()
        guard (-100...100).contains(offset), let idx = values.firstIndex(where: { $0.id == sourceID }),
              values[idx].videoID == nil, values[idx].mediaDigest == digest,
              let line = values[idx].index(of: .init(cue), preferring: preferredIndex) else {
            throw LocalTrackError.invalidFile
        }
        try updateRetry(&values, sourceIndex: idx, position: .init(sourceID: sourceID, line: line, youtube: false),
                        exact: exact, offset: offset)
    }

    /// Only a validated, explicitly saved source can enter the private queue. Web backup is not involved.
    public func record(_ position: MediaShelfPosition, exact: Bool, offset: Int) throws {
        var values = try all()
        guard (-100...100).contains(offset), let idx = values.firstIndex(where: { $0.id == position.sourceID }),
              (values[idx].videoID != nil) == position.youtube, values[idx].lines.indices.contains(position.line)
        else { throw LocalTrackError.invalidFile }
        if position.retryEnd != nil {
            _ = try YouTubeCaptions(saved: values[idx]).restoredLocation(position, source: values[idx])
        }
        try updateRetry(&values, sourceIndex: idx, position: position, exact: exact, offset: offset)
    }

    private func updateRetry(_ values: inout [MediaShelfSource], sourceIndex idx: Int,
                             position: MediaShelfPosition, exact: Bool, offset: Int) throws {
        let source = values[idx]
        var retries = source.retries ?? []
        retries.removeAll { $0.line == position.line && $0.end == position.retryEnd }
        if !exact {
            retries.insert(.init(line: position.line, offset: offset, end: position.retryEnd), at: 0)
            retries = Array(retries.prefix(64))
        }
        guard retries != (source.retries ?? []) else { return }
        values[idx].retries = retries.isEmpty ? nil : retries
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
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }
}
