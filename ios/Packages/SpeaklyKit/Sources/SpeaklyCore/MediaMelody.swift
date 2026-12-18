import Foundation

/// Same rounded 16 kHz beat, rest, two partials and envelope as src/songAudio.js.
public struct MediaMelody: Codable, Sendable {
    public let bpm: Int
    public let rows: [[Int]]

    public init(bpm: Int, rows: [[Int]]) {
        self.bpm = bpm
        self.rows = rows
    }

    public var isValid: Bool {
        (60...180).contains(bpm) && (1...12).contains(rows.count)
            && rows.allSatisfy {
                (1...16).contains($0.count) && $0.allSatisfy { (0...100).contains($0) }
            }
    }

    public var samplesPerBeat: Int {
        isValid ? Int((960_000.0 / Double(bpm)).rounded()) : 0
    }

    public var lineStarts: [Double] {
        guard isValid else { return [] }
        var cursor = 0
        let length = samplesPerBeat
        return rows.map { row in
            defer { cursor += row.count * length }
            return Double(cursor) / 16_000
        }
    }

    /// Only render requested row(s). Never allocate for an invalid or unbounded score.
    public func wave(line: Int? = nil) throws -> Data {
        guard isValid else { throw PracticeError.content }
        let pitches: [Int]
        if let line {
            guard rows.indices.contains(line) else { throw PracticeError.content }
            pitches = rows[line]
        } else {
            pitches = rows.flatMap { $0 }
        }
        let length = samplesPerBeat
        let size = pitches.count * length * 2
        var result = Data(capacity: 44 + size)
        func append(_ value: Int, width: Int) {
            for offset in 0..<width {
                result.append(UInt8(truncatingIfNeeded: value >> (8 * offset)))
            }
        }
        result.append(contentsOf: "RIFF".utf8)
        append(36 + size, width: 4)
        result.append(contentsOf: "WAVEfmt ".utf8)
        for value in [16, 65_537, 16_000, 32_000] { append(value, width: 4) }
        append(2, width: 2)
        append(16, width: 2)
        result.append(contentsOf: "data".utf8)
        append(size, width: 4)
        var notes = [0: Data(repeating: 0, count: length * 2)]
        for pitch in pitches {
            try Task.checkCancellation()
            if let cached = notes[pitch] {
                result.append(cached)
                continue
            }
            let frequency = 440 * pow(2.0, Double(pitch - 69) / 12)
            var samples = Data(capacity: length * 2)
            for index in 0..<length {
                let t = Double(index) / 16_000
                let phase = 2 * Double.pi * frequency * t
                let envelope = min(1, t * 125, Double(length - index) / 400) * exp(-4 * t)
                let floating = Float(envelope * (0.35 * sin(phase) + 0.07 * sin(2 * phase)))
                let sample = Int16(Double(floating) * 32_767)
                samples.append(UInt8(truncatingIfNeeded: sample))
                samples.append(UInt8(truncatingIfNeeded: sample >> 8))
            }
            notes[pitch] = samples
            result.append(samples)
        }
        return result
    }
}
