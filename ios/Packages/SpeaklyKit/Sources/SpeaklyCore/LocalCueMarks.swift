import Foundation

/// Local-only marks, unrelated to backup/sync. No source path, subtitle text, title or audio.
public struct LocalCueMarks: Sendable {
    private struct Record: Codable {
        let schema: Int
        let positions: [String: [Int]]
    }

    private var stored: [String: [Int]] = [:]

    public init() {}

    public static let limit = 256 * 1024

    public init(data: Data) throws {
        guard data.count <= Self.limit else { throw LocalTrackError.size }
        let value = try JSONDecoder().decode(Record.self, from: data)
        guard value.schema == 1, value.positions.count <= 128 else { throw LocalTrackError.invalidFile }
        for (digest, times) in value.positions {
            guard Self.valid(digest), (1...128).contains(times.count),
                  times == Array(Set(times)).sorted(), times.allSatisfy({ (0...7_200_000).contains($0) })
            else { throw LocalTrackError.invalidFile }
        }
        stored = value.positions
    }

    public func encoded() throws -> Data {
        let data = try JSONEncoder().encode(Record(schema: 1, positions: stored))
        guard data.count <= Self.limit else { throw LocalTrackError.size }
        return data
    }

    public var isEmpty: Bool { stored.isEmpty }

    public func markedIndices(_ track: LocalTrack, digest: String) -> [Int] {
        let marks = Set(stored[digest] ?? [])
        guard !marks.isEmpty else { return [] }
        return track.cues.indices.filter { marks.contains(Self.milliseconds(track.cues[$0])) }
    }

    public mutating func toggle(_ track: LocalTrack, index: Int, digest: String) throws {
        guard track.cues.indices.contains(index), Self.valid(digest) else { throw LocalTrackError.invalidFile }
        let value = Self.milliseconds(track.cues[index])
        var positions = stored[digest] ?? []
        if let i = positions.firstIndex(of: value) {
            positions.remove(at: i)
        } else {
            guard positions.count < 128, !positions.isEmpty || stored.count < 128 else { throw LocalTrackError.size }
            positions.append(value)
            positions.sort()
        }
        if positions.isEmpty { stored.removeValue(forKey: digest) }
        else { stored[digest] = positions }
    }

    private static func milliseconds(_ cue: LocalTrack.Cue) -> Int { Int((cue.start * 1000).rounded()) }

    private static func valid(_ digest: String) -> Bool {
        digest.utf8.count == 64 && digest.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}

@MainActor
public protocol LocalCueMarker: AnyObject {
    func marks(for id: UUID, toggling index: Int?) async throws -> [Int]
    func clearCueMarks() async throws
}
