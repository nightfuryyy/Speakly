import Foundation

/// Recheck the exact route shown on the confirmation before sending and after
/// return. Never unlock/configure a provider or change the user's fallback.
struct InterviewTextRoute: Sendable {
    let provider: String
    var revision: UInt64 { settings.revision }
    private let client: any AIClient
    private let settings: AIState

    init?(client: any AIClient, settings: AIState, english: Bool) {
        guard settings.textReady else { return nil }
        self.client = client
        self.settings = settings
        let backup = !settings.useManagedText && settings.textFallback && settings.canOfferBackup
        let extra = backup ? (english ? " → api.groq.com if needed" : " → api.groq.com nếu cần") : ""
        let router = !settings.useManagedText && (settings.primary == .router || settings.destination == "openrouter.ai")
        let routed = router ? (english ? " + routed model provider" : " + bên chạy mô hình") : ""
        provider = settings.textDestination + routed + extra
    }

    private func verify() async throws {
        try Task.checkCancellation()
        let current = await client.snapshot()
        guard current.textReady, current.useManagedText == settings.useManagedText,
              current.textDestination == settings.textDestination, current.revision == settings.revision,
              current.primary == settings.primary,
              current.destination == settings.destination, current.textFallback == settings.textFallback,
              current.canOfferBackup == settings.canOfferBackup,
              current.model(for: current.primary) == settings.model(for: settings.primary)
        else { throw InterviewError.unavailable }
        try Task.checkCancellation()
    }

    func send(_ instruction: String, text: String, limit: Int, invalid: InterviewError) async throws -> Data {
        try await verify()
        let result = try await client.generate(system: instruction, user: text,
                                               revision: settings.revision)
        try await verify()
        let accepted = settings.useManagedText
            ? result.provider == .gemini || (settings.managedAllowGroq && result.provider == .groq)
            : result.provider == settings.primary || (settings.canOfferBackup && settings.textFallback && result.provider == .groq)
        guard accepted, result.text.utf8.count <= limit else { throw invalid }
        var text = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("\u{60}\u{60}\u{60}json\n") && text.hasSuffix("\n\u{60}\u{60}\u{60}") {
            text = String(text.dropFirst(8).dropLast(4))
        }
        return Data(text.utf8)
    }
}
