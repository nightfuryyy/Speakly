import Foundation

public enum LocalTranscriptError: Error, Equatable, Sendable {
    case unavailable, permission, noResult, timeout, invalidAudio
}

/// Match the web's typed comparison independently of speech recognition.
/// Transcript differences are not a pronunciation score.
public enum LocalComparison {
    public static func compare(reference: String, draft: String) throws -> [MediaDictation.Edit] {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, draft.utf16.count <= 800 else { throw PracticeError.content }
        let edits = try MediaDictation.check([reference], answer: draft).edits
        guard edits.contains(where: { $0.actual != nil }) else { throw PracticeError.content }
        return edits
    }
}

/// Accept only the exact little-endian mono linear PCM format produced by Take.
/// This is not an importer. Do not use for arbitrary files or network data.
package struct CapturedSpeech: Sendable {
    package let rate: Int
    package let frames: Int
    package let wav: Data

    package init(wav: Data) throws {
        guard wav.count >= 44, wav.count <= 44 + 192_000 * 45 * 2 else {
            throw LocalTranscriptError.invalidAudio
        }
        let header = [UInt8](wav.prefix(44))
        func read(_ i: Int, _ size: Int = 4) -> Int {
            (0..<size).reduce(0) { $0 | (Int(header[i + $1]) << (8 * $1)) }
        }
        let sampleRate = read(24)
        let length = read(40)
        guard header.starts(with: "RIFF".utf8), read(4) == wav.count - 8,
              header[8..<16].elementsEqual("WAVEfmt ".utf8), read(16) == 16, read(20, 2) == 1,
              read(22, 2) == 1, (8_000...192_000).contains(sampleRate),
              read(28) == sampleRate * 2, read(32, 2) == 2, read(34, 2) == 16,
              header[36..<40].elementsEqual("data".utf8), length == wav.count - 44,
              length.isMultiple(of: 2), (sampleRate / 4...sampleRate * 45).contains(length / 2)
        else { throw LocalTranscriptError.invalidAudio }
        self.wav = wav
        rate = sampleRate
        frames = length / 2
    }
}
