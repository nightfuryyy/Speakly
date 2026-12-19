import Foundation

public enum LocalTranscriptError: Error, Equatable, Sendable {
    case unavailable, permission, noResult, timeout, invalidAudio, tooLong
}

/// Match the web's typed comparison independently of speech recognition.
/// Transcript differences are not a pronunciation score.
public enum LocalComparison {
    // The longest study-document text is 1,800 UTF-16 units. MediaDictation
    // independently bounds bytes and tokens before allocating its alignment.
    public static let maximumDraftUnits = 1_800

    public static func result(reference: String, draft: String) throws -> MediaDictation {
        guard draft.utf16.count <= maximumDraftUnits, MediaDictation.containsWords(draft) else {
            throw PracticeError.content
        }
        return try MediaDictation.check([reference], answer: draft)
    }

    public static func compare(reference: String, draft: String) throws -> [MediaDictation.Edit] {
        try result(reference: reference, draft: draft).edits
    }
}

public enum LocalFeedbackPrompt: Equatable, Sendable {
    case reference(String), freeResponse

    public var reference: String? {
        if case let .reference(text) = self { return text }
        return nil
    }
}

extension LearningDeck {
    /// Questions and example answers are not reference scripts. Never score a
    /// learner's own reply against the question or against a suggested answer.
    public func feedbackPrompt(at index: Int) -> LocalFeedbackPrompt? {
        guard cards.indices.contains(index) else { return nil }
        let card = cards[index]
        switch kind {
        case .routine:
            if index == 1 { return .reference(card.text) }
            return index == 2 ? .freeResponse : nil
        case .roleplay, .reply: return .freeResponse
        case .topic, .vocabulary: return .reference(card.text)
        case .speaking, .reading:
            return card.answer == nil ? .reference(card.text) : .freeResponse
        }
    }
}

public extension MediaDictation {
    var matchedWordCount: Int { edits.lazy.filter { $0.kind == .correct }.count }
    var referenceWordCount: Int { edits.lazy.filter { $0.expected != nil }.count }
}

/// Accept only the exact little-endian mono linear PCM format produced by Take.
/// This is not an importer. Do not use for arbitrary files or network data.
package struct CapturedSpeech: Sendable {
    package let rate: Int
    package let frames: Int
    package let wav: Data

    package init(wav: Data) throws {
        try self.init(wav: wav, maxSeconds: 45)
    }

    private init(wav: Data, maxSeconds: Int) throws {
        guard wav.count >= 44, wav.count <= 44 + 192_000 * 90 * 2 else {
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
              length.isMultiple(of: 2), length / 2 >= sampleRate / 4
        else { throw LocalTranscriptError.invalidAudio }
        guard length / 2 <= sampleRate * maxSeconds else { throw LocalTranscriptError.tooLong }
        self.wav = wav
        rate = sampleRate
        frames = length / 2
    }
    /// Validate the whole take first. Form balanced, contiguous slices so a
    /// 45.01-second take never becomes an unusably short trailing fragment.
    package static func segments(_ wav: Data) throws -> [CapturedSpeech] {
        let full = try CapturedSpeech(wav: wav, maxSeconds: 90)
        guard full.frames > 45 * full.rate else { return [full] }
        let split = full.frames / 2
        return try [0..<split, split..<full.frames].map { span in
            var result = Data(wav.prefix(44))
            func put(_ position: Int, _ number: Int) {
                for n in 0..<4 { result[position + n] = UInt8(truncatingIfNeeded: number >> (n * 8)) }
            }
            put(4, 36 + span.count * 2)
            put(40, span.count * 2)
            let offset = wav.startIndex + 44
            result.append(wav[(offset + 2 * span.lowerBound)..<(offset + 2 * span.upperBound)])
            return try CapturedSpeech(wav: result)
        }
    }

}
