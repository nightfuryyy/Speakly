import Foundation

/// A local lesson keeps opaque identity, never file names, security-scoped URLs or bookmarks.
public struct LocalTrack: Identifiable, Sendable {
    public struct Cue: Identifiable, Sendable, Equatable {
        public let id: Int
        public let start, end: Double
        public let text: String
    }
    public let id: UUID
    public let duration: Double
    public let cues: [Cue]

    public static let maximumBytes = 300_000_000
    public static let subtitleBytes = 5_000_000
    public static let extensions: Set<String> = ["wav", "m4a", "mp3", "mov", "mp4"]

    /// Container check before opening the bounded, app-owned copy with the system decoder.
    /// A header match is not codec validation.
    public static func matchesHeader(_ bytes: Data, fileExtension ext: String) -> Bool {
        guard bytes.count >= 12 else { return false }
        let header = [UInt8](bytes.prefix(12))
        switch ext.lowercased() {
        case "wav":
            return header.starts(with: "RIFF".utf8) && header[8...].elementsEqual("WAVE".utf8)
        case "mp3":
            return header.starts(with: "ID3".utf8) || (header[0] == 255 && header[1] & 0xe6 == 0xe2)
        case "m4a", "mp4", "mov":
            let brand = String(decoding: header[8...], as: UTF8.self)
            return header[4..<8].elementsEqual("ftyp".utf8)
                && ["M4A ", "qt  ", "isom", "iso2", "iso4", "iso5", "iso6", "mp41", "mp42", "avc1"].contains(brand)
        default: return false
        }
    }

    /// Preserve subtitle boundaries; never invent per-word timestamps.
    public init(id: UUID, subtitles: Data, duration: Double, join: Bool) throws {
        guard duration.isFinite, duration > 0, duration <= 7200 else { throw LocalTrackError.duration }
        self.id = id
        self.duration = duration
        cues = try Self.captionCues(subtitles, duration: duration, join: join)
    }

    /// The caller sets an independent ceiling for imported subtitles without a local movie.
    static func captionCues(_ subtitles: Data, duration: Double, join: Bool) throws -> [Cue] {
        guard subtitles.count <= Self.subtitleBytes else { throw LocalTrackError.size }
        guard var text = String(data: subtitles, encoding: .utf8), !text.contains("\0") else {
            throw LocalTrackError.subtitles
        }
        if text.first == "\u{FEFF}" { text.removeFirst() }
        text = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        guard text.utf8.lazy.filter({ $0 == 10 }).prefix(100_000).count < 100_000 else {
            throw LocalTrackError.size
        }
        var parsed: [Cue] = []
        var speakerChange = Set<Int>()
        var window: (Double, Double)?
        var lines: [String] = []
        var length = 0
        func flush() throws {
            defer { window = nil; lines.removeAll(keepingCapacity: true); length = 0 }
            guard let (start, end) = window, !lines.isEmpty, length <= 1500 else { return }
            if lines.count > 1 && lines.last?.allSatisfy(\.isNumber) == true { lines.removeLast() }
            let line = lines.joined(separator: " ")
            let words = Self.words(line)
            guard !words.isEmpty else { return }
            guard parsed.count < 10_000 else { throw LocalTrackError.size }
            let id = parsed.count
            if let first = line.first, "-–—".contains(first) || line.lowercased().contains("<v ") {
                speakerChange.insert(id)
            }
            parsed.append(Cue(id: id, start: start, end: end, text: words))
        }
        var lineCount = 0
        var metadataBlock = false
        let firstLine = text.prefix { $0 != "\n" }.trimmingCharacters(in: .whitespaces)
        let isVTT = firstLine == "WEBVTT" || firstLine.hasPrefix("WEBVTT ")
            || firstLine.hasPrefix("WEBVTT\t")
        for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
            lineCount += 1
            if lineCount.isMultiple(of: 128) { try Task.checkCancellation() }
            if lineCount > 100_000 { throw LocalTrackError.size }
            let row = raw.trimmingCharacters(in: .whitespaces)
            if row.isEmpty {
                metadataBlock = false
                try flush()
            } else if metadataBlock {
                continue
            } else if isVTT, window == nil,
                      row == "STYLE" || row == "REGION" || row == "NOTE" || row.hasPrefix("NOTE ")
                          || row.hasPrefix("NOTE\t") {
                metadataBlock = true
            } else if let arrow = row.range(of: "-->") {
                try flush()
                let lhs = row[..<arrow.lowerBound].trimmingCharacters(in: .whitespaces)
                let rhs = row[arrow.upperBound...].split(whereSeparator: \.isWhitespace).first
                if let rhs, let start = Self.time(lhs), let end = Self.time(String(rhs)),
                   start < end, end - start <= 60, start < duration, end <= duration + 0.25 {
                    window = (start, min(end, duration))
                }
            } else if window != nil && length <= 1500 {
                length += row.utf8.count
                if length <= 1500 { lines.append(row) }
            }
        }
        try flush()
        guard !parsed.isEmpty else { throw LocalTrackError.subtitles }
        parsed.sort { $0.start == $1.start ? $0.id < $1.id : $0.start < $1.start }
        var results: [Cue] = []
        for cue in parsed {
            if join, let prior = results.last, !speakerChange.contains(cue.id),
               cue.start >= prior.end - 0.02, cue.start - prior.end < 0.85,
               cue.end > prior.end, cue.end - prior.start <= 15,
               prior.text.range(of: #"[.!?…]["”’']?$"#, options: .regularExpression) == nil,
               prior.text.split(separator: " ").count + cue.text.split(separator: " ").count <= 40 {
                results[results.count - 1] = Cue(id: prior.id, start: prior.start, end: cue.end,
                                                 text: prior.text + " " + cue.text)
            } else {
                results.append(cue)
            }
        }
        return results
    }

    public func range(index: Int, offsetTenths: Int) -> Range<Double>? {
        guard cues.indices.contains(index), (-100...100).contains(offsetTenths) else { return nil }
        let item = cues[index]
        let shift = Double(offsetTenths) / 10
        let start = max(0, item.start + shift)
        let end = min(duration, item.end + shift)
        guard end - start >= 0.05 else { return nil }
        return start..<end
    }

    private static func time(_ value: String) -> Double? {
        guard (4...16).contains(value.utf8.count), value.utf8.allSatisfy({ (48...57).contains($0) ||
            $0 == 58 || $0 == 44 || $0 == 46 }) else { return nil }
        let parts = value.split(separator: ":", omittingEmptySubsequences: false)
        guard (2...3).contains(parts.count) else { return nil }
        let minutesPart = parts[parts.count - 2]
        let secondParts = parts[parts.count - 1].split(omittingEmptySubsequences: false) { $0 == "," || $0 == "." }
        guard secondParts.count == 1 || secondParts.count == 2,
              (1...2).contains(minutesPart.count), let minutes = Int(minutesPart), minutes < 60,
              secondParts[0].count == 2, let seconds = Int(secondParts[0]), seconds < 60,
              let hours = Int(parts.count == 3 ? String(parts[0]) : "0"), hours <= 24 else { return nil }
        let integer = Double(hours * 3600 + minutes * 60 + seconds)
        guard secondParts.count == 2 else { return integer }
        guard (1...3).contains(secondParts[1].count), let fraction = Double("0." + String(secondParts[1])) else {
            return nil
        }
        return integer + fraction
    }

    private static func words(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: #"\{\\[^}]*\}|<[^>]*>|\[[^\]]*\]|\([^)]*\)|[♪♫]"#,
                                            with: " ", options: .regularExpression)
        for (match, value) in [("&#39;", "'"), ("&apos;", "'"), ("&quot;", "\""),
                                ("&nbsp;", " "), ("&amp;", "&")] {
            text = text.replacingOccurrences(of: match, with: value, options: .caseInsensitive)
        }
        return text.split(whereSeparator: \.isWhitespace).filter { token in
            token.utf8.contains { (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) }
        }.joined(separator: " ")
    }
}

public enum LocalTrackError: Error, Sendable, Equatable {
    case size, invalidFile, codec, duration, subtitles, unavailable, outOfRange
}

@MainActor
public protocol LocalMediaService: AnyObject {
    func open(media: URL, subtitles: URL, join: Bool) async throws -> LocalTrack
    func play(id: UUID, index: Int, offset: Int, rate: Double) async throws
    func stop()
    func close()
}
