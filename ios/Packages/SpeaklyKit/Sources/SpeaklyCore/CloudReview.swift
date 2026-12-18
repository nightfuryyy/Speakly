import Foundation

/// Only an explicitly selected, own-key service can receive this short take.
public struct CloudApproval: Sendable {
    public let revision: UInt64
    public let primary: AIVendor
    public let allowGroq: Bool

    public init?(state: AIState, confirmed: Bool) {
        guard confirmed, state.ready, state.primary == .gemini || state.primary == .groq else { return nil }
        revision = state.revision
        primary = state.primary
        allowGroq = state.canOfferBackup && state.recordingFallback
    }

    public func valid(in state: AIState) -> Bool {
        state.enabled && state.ready && revision == state.revision && primary == state.primary &&
            allowGroq == (state.canOfferBackup && state.recordingFallback)
    }
}

public struct CloudFeedback: Sendable {
    public let provider: AIVendor
    public let transcript: String
    public let textOnly: Bool
    public let meaning: String
    public let usage: String
    public let suggestion: String
    public let pronunciation: String
    public let focus: String

    public init(review: RecordingReview) throws {
        var raw = review.feedback.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.hasPrefix(String(repeating: "\u{60}", count: 3)) {
            guard let firstLine = raw.firstIndex(of: "\n"), raw.hasSuffix(String(repeating: "\u{60}", count: 3)) else {
                throw AIFailure(.schema)
            }
            raw = String(raw[firstLine...].dropLast(3))
        }
        guard raw.utf8.count <= 128 * 1024,
              let object = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any]
        else { throw AIFailure(.schema) }
        func read(_ name: String) -> String {
            guard let text = object[name] as? String else { return "" }
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard value.unicodeScalars.contains(where: {
                !CharacterSet.whitespacesAndNewlines.contains($0) && !CharacterSet.controlCharacters.contains($0)
            }) else { return "" }
            return String(value.prefix(800))
        }
        provider = review.provider
        transcript = review.transcript
        textOnly = review.textOnly || review.provider != .gemini
        usage = read("usage")
        meaning = read("meaning")
        suggestion = read("suggestion")
        pronunciation = textOnly ? "" : read("pronunciation")
        let word = read("focus")
        focus = !pronunciation.isEmpty &&
            word.range(of: #"^[a-zA-Z'’]{1,30}$"#, options: .regularExpression) != nil ? word : ""
        guard !usage.isEmpty || !suggestion.isEmpty || !meaning.isEmpty || !pronunciation.isEmpty else {
            throw AIFailure(.schema)
        }
    }
}

public enum CloudStage: Sendable {
    case preparing
    case transcribing(AIVendor, Int)
    case feedback(AIVendor, Int, textOnly: Bool)
    case waiting
}

public protocol CloudReviewClient: AIClient {
    func reviewRecording(audio: Data, target: String, english: Bool, approval: CloudApproval,
                         update: @escaping @Sendable (CloudStage) -> Void) async throws -> CloudFeedback
}

/// This separate capability never appears on a fake or imported-file recorder
/// by default. The original data stays under the local recorder's lifetime.
@MainActor public protocol ReviewTakeSource: PracticeAudio {
    func takeForApprovedReview() throws -> Data
}

public enum ReviewWave {
    public static let outputRate = 16_000
    public static let maximumDuration = 45

    /// Speakly produces a fixed 44-byte RIFF header. Reject extra chunks,
    /// metadata, inconsistent sizes, non-mono PCM and oversized inputs.
    public static func validate(_ data: Data, ready: Bool) throws -> Int {
        guard data.count >= 44, data.count <= 44 + 2 * 192_000 * maximumDuration else {
            throw AIFailure(.audio)
        }
        let bytes = Array(data.prefix(44))
        func tag(_ i: Int, _ expected: String) -> Bool {
            bytes[i..<(i + 4)].elementsEqual(expected.utf8)
        }
        func short(_ i: Int) -> Int { Int(bytes[i]) | Int(bytes[i + 1]) << 8 }
        func number(_ i: Int) -> Int { short(i) | short(i + 2) << 16 }
        let rate = number(24)
        let size = data.count - 44
        guard tag(0, "RIFF"), number(4) == data.count - 8, tag(8, "WAVE"), tag(12, "fmt "),
              number(16) == 16, short(20) == 1, short(22) == 1, (8_000...192_000).contains(rate),
              !ready || rate == outputRate, number(28) == rate * 2, short(32) == 2,
              short(34) == 16, tag(36, "data"), number(40) == size, size.isMultiple(of: 2),
              size / 2 >= rate / 4, size / 2 <= rate * maximumDuration
        else { throw AIFailure(.audio) }
        if ready {
            let voiced = data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) -> Bool in
                var samples = 0
                var energy = 0.0
                for i in 0..<(size / 2) {
                    let raw = Int(buffer[44 + i * 2]) | (Int(buffer[45 + i * 2]) << 8)
                    let sample = Double(Int16(truncatingIfNeeded: raw)) / 32768
                    energy += sample * sample
                    if (i + 1).isMultiple(of: rate / 50) {
                        if energy >= 0.000_004 * Double(rate / 50) { samples += rate / 50 }
                        if samples >= rate / 10 { return true }
                        energy = 0
                    }
                }
                return false
            }
            guard voiced else { throw AIFailure(.audio) }
        }
        return rate
    }
}

extension RecordingReview {
    package static func groq(transcript: String, feedback: String) -> RecordingReview {
        RecordingReview(textOnly: true, provider: .groq, transcript: transcript, feedback: feedback)
    }
}
