import Foundation

public enum AIVoice: String, CaseIterable, Sendable {
    case kore = "Kore", puck = "Puck", aoede = "Aoede"
    case hannah, troy, austin

    public var vendor: AIVendor {
        switch self {
        case .kore, .puck, .aoede: .gemini
        case .hannah, .troy, .austin: .groq
        }
    }
    public var model: String {
        vendor == .gemini ? "gemini-3.8-flash-lite-tts" : "canopylabs/orpheus-v1-english"
    }
    public var limit: Int { vendor == .gemini ? 1600 : 200 }

    /// A single explicit tap sends one bounded piece of text to one service.
    public func accepts(_ text: String) -> Bool {
        guard text.utf16.count <= limit, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        return text.unicodeScalars.allSatisfy {
            !CharacterSet.controlCharacters.contains($0) || $0 == "\n" || $0 == "\t"
        }
    }
}

/// Reads one bundled lesson sentence aloud. The caller keeps the device voice for when this fails.
public protocol SampleVoiceClient: Sendable {
    func sampleAudio(_ text: String) async throws -> Data
}

public extension AIState {
    /// Text AI alone never opts a lesson into online speech.
    var sampleVoices: [AIVoice] {
        guard enabled, let voice, voice.vendor == primary, (keyCounts[primary] ?? 0) > 0 else { return [] }
        return [voice]
    }
}

public extension AIClient {
    // Offline-only clients are not required to make requests.
    func speak(text: String, revision: UInt64) async throws { throw AIFailure(.disabled) }
}
