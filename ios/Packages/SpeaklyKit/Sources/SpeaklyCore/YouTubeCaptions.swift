import Foundation

/// Per-session, caller-supplied timed subtitles. Does not describe or fetch remote media.
public struct YouTubeCaptions: Sendable {
    public struct Scene: Identifiable, Equatable, Sendable {
        public var id: Int { cueIndices.lowerBound }
        public let cueIndices: Range<Int>
        public let start, end: Double
    }
    public struct Seek: Equatable, Sendable {
        public let milliseconds: Int
    }

    public static let ceiling: Double = 86_400
    public static let subtitleBytes = LocalTrack.subtitleBytes
    public let cues: [LocalTrack.Cue]
    public let scenes: [Scene]

    public init(data: Data) throws {
        let parsed = try LocalTrack.captionCues(data, duration: Self.ceiling, join: false)
        var cues: [LocalTrack.Cue] = []
        var recent = Set<CaptionKey>()
        var last: Double?
        for cue in parsed {
            // The parser sorted by timestamp. Remove exact repeats, not rephrases or later dialogue.
            if last != cue.start { recent.removeAll(keepingCapacity: true) }
            last = cue.start
            let key = CaptionKey(end: cue.end, text: cue.text)
            if recent.insert(key).inserted { cues.append(cue) }
        }
        self.cues = cues
        scenes = try Self.group(cues)
    }

    /// Restore only a validated, explicitly saved document; reading it does not load a player.
    public init(saved source: MediaShelfSource) throws {
        try source.validate()
        guard source.videoID != nil else { throw LocalTrackError.invalidFile }
        cues = source.lines.enumerated().map { index, line in
            LocalTrack.Cue(id: index, start: line.start, end: line.end, text: line.text)
        }
        scenes = try Self.group(cues)
    }

    public enum Location: Equatable, Sendable { case scene(Int), line(Int) }

    /// The complete offline destination for a saved search hit, resume action, or review retry.
    /// A UI can publish the validated input and exact selection together, without observing text-field changes.
    public struct RestoredPassage: Sendable {
        public let clip: YouTubeClip
        public let captions: YouTubeCaptions
        public let sourceID: UUID
        public let title: String
        public let location: Location
        public let offset: Int
        public let opensDictation: Bool

        public init(source: MediaShelfSource, position: MediaShelfPosition) throws {
            guard let video = source.videoID, let clip = YouTubeClip(video), clip.id == video else {
                throw LocalTrackError.invalidFile
            }
            let captions = try YouTubeCaptions(saved: source)
            let location = try captions.restoredLocation(position, source: source)
            let offset = position.retryOffset ?? position.cardOffset ?? source.offset
            guard (-100...100).contains(offset) else { throw LocalTrackError.invalidFile }
            self.clip = clip
            self.captions = captions
            sourceID = source.id
            title = source.title
            self.location = location
            self.offset = offset
            opensDictation = position.retryOffset != nil
        }
    }

    public func restoredLocation(_ position: MediaShelfPosition, source: MediaShelfSource) throws -> Location {
        guard position.sourceID == source.id, position.youtube, source.videoID != nil,
              cues.indices.contains(position.line) else { throw LocalTrackError.invalidFile }
        let end: Int?
        if let retryEnd = position.retryEnd { end = retryEnd }
        else if position.resumeSelection {
            guard position.line == source.selection, let savedEnd = source.sceneEnd else { throw LocalTrackError.subtitles }
            end = savedEnd
        } else { end = nil }
        guard let end else { return .line(position.line) }
        guard end > position.line, end <= cues.count,
              let scene = scenes.firstIndex(where: { $0.cueIndices == (position.line..<end) })
        else { throw LocalTrackError.subtitles }
        return .scene(scene)
    }

    /// Positive offset moves subtitles later. No edits, retiming of words, or out-of-range seek.
    public static func seek(start: Double, offsetTenths: Int) -> Seek? {
        guard start.isFinite, (0..<ceiling).contains(start), (-100...100).contains(offsetTenths) else { return nil }
        let placed = start + Double(offsetTenths) / 10
        guard (0..<ceiling).contains(placed) else { return nil }
        let milliseconds = Int((placed * 1000).rounded())
        guard milliseconds < 86_400_000 else { return nil }
        return Seek(milliseconds: milliseconds)
    }

    private struct CaptionKey: Hashable {
        let end: Double
        let text: String
    }

    private static func group(_ cues: [LocalTrack.Cue]) throws -> [Scene] {
        let count = cues.count
        var nextScene = [Scene?](repeating: nil, count: count)
        var best = [Int](repeating: 0, count: count + 1)
        let endsSentence = cues.map { cue in
            cue.text.trimmingCharacters(in: CharacterSet(charactersIn: "\"”»’')]}"))
                .last.map { ".!?…".contains($0) } ?? false
        }
        let wordCounts = cues.map { $0.text.split(separator: " ").count }
        let limit = 96 // Bound work even for many overlapping captions.
        let gapLimit = 1.25

        // Reverse DP chooses non-overlapping scenes maximizing covered dialogue, with an
        // explicit preference for natural punctuation boundaries and ~20 s duration.
        // It can leave unsuitable cues for single-line practice instead of padding with silence.
        for i in cues.indices.reversed() {
            if i.isMultiple(of: 64) { try Task.checkCancellation() }
            best[i] = best[i + 1]
            let start = cues[i].start
            let cleanStart = i == 0 || endsSentence[i - 1] || start - cues[i - 1].end >= 0.5
            var end = start
            var coverage = 0.0
            var words = 0
            for j in i..<min(count, i + limit) {
                let cue = cues[j]
                guard cue.start - end <= gapLimit else { break }
                let later = max(end, cue.end)
                let span = later - start
                guard span <= 30 else { break }
                coverage += max(0, cue.end - max(cue.start, end))
                end = later
                words += wordCounts[j]
                guard span >= 10, words >= 8, coverage >= span * 0.60, Double(words) >= span * 0.65 else {
                    continue
                }
                // Do not end while the next cue has already started.
                if j + 1 < count && cues[j + 1].start < end { continue }
                let value = Int(coverage * 100) + (cleanStart ? 28 : 0) + (endsSentence[j] ? 42 : 0)
                    - Int(abs(span - 20) * 8) - 40 + best[j + 1]
                if value > best[i] {
                    nextScene[i] = Scene(cueIndices: i..<(j + 1), start: start, end: end)
                    best[i] = value
                }
            }
        }
        var i = 0
        var output: [Scene] = []
        while i < count {
            if let scene = nextScene[i] {
                output.append(scene)
                i = scene.cueIndices.upperBound
            } else {
                i += 1
            }
        }
        return output
    }
}
