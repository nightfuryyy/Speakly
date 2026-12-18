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

public extension AIClient {
    // Offline-only clients are not required to make requests.
    func speak(text: String, revision: UInt64) async throws { throw AIFailure(.disabled) }
}
