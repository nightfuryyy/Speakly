import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SpeaklyCore
@testable import SpeaklyServices
import Testing

private let voiceFixture = Data([
    82, 73, 70, 70, 40, 0, 0, 0, 87, 65, 86, 69,
    102, 109, 116, 32, 16, 0, 0, 0, 1, 0, 1, 0, 128, 62, 0, 0,
    0, 125, 0, 0, 2, 0, 16, 0, 100, 97, 116, 97, 4, 0, 0, 0,
    0, 0, 1, 0
] as [UInt8])

private actor VoiceTransport: AIHTTPTransport {
    private var sent = [String]()
    private let failure: Bool
    init(failure: Bool = false) { self.failure = failure }
    func requests() -> [String] { sent }

    func send(_ request: URLRequest) async throws -> AIHTTPReply {
        guard let url = request.url?.absoluteString,
              let data = request.httpBody,
              let input = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AIFailure(.schema)
        }
        sent.append(url)
        let text = String(decoding: data, as: UTF8.self)
        guard text.contains("Hello"), !text.contains("audio/wav"), !text.contains("inlineData"),
              !text.contains("fakeOnly") else { throw AIFailure(.schema) }
        if failure { return AIHTTPReply(status: 503, data: Data()) }
        switch url {
        case AISpeechService.google:
            guard request.value(forHTTPHeaderField: "x-goog-api-key") != nil,
                  request.value(forHTTPHeaderField: "Authorization") == nil,
                  input["store"] as? Bool == false, input["model"] as? String == AIVoice.kore.model,
                  text.contains("speech_metadata") && text.contains("Kore")
            else { throw AIFailure(.settings) }
            let payload = ["output_audio": ["data": voiceFixture.base64EncodedString()]]
            return AIHTTPReply(status: 200, data: try JSONSerialization.data(withJSONObject: payload))
        case AISpeechService.groq:
            guard request.value(forHTTPHeaderField: "x-goog-api-key") == nil,
                  request.value(forHTTPHeaderField: "Authorization") != nil,
                  input["response_format"] as? String == "wav", input["voice"] as? String == "hannah",
                  input["model"] as? String == AIVoice.hannah.model else { throw AIFailure(.settings) }
            return AIHTTPReply(status: 200, data: voiceFixture)
        default: throw AIFailure(.redirect)
        }
    }
}

private struct VoicePlayer: AIVoicePlayer {
    @MainActor func play(_ data: Data) async throws {
        guard data == voiceFixture else { throw AIFailure(.audio) }
    }
}

private func configureVoice(_ transport: VoiceTransport, provider: AIVendor) async throws -> PersonalAI {
    let ai = PersonalAI(transport: transport, clock: AIClockFixture(), player: VoicePlayer())
    let key = AISecret((provider == .groq ? "gsk_" : "AQ.") + "fakeOnly")
    _ = try await ai.apply(.add(vendor: provider, secret: key, confirmed: true, base: "", model: ""), revision: 0)
    _ = try await ai.apply(.primary(provider), revision: 1)
    _ = try await ai.apply(.enabled(true), revision: 2)
    return ai
}

@Test func onlineVoiceRequiresFreshExplicitPermissionAndUsesOnlyText() async throws {
    for voice in [AIVoice.kore, .hannah] {
        let transport = VoiceTransport()
        let ai = try await configureVoice(transport, provider: voice.vendor)
        do {
            try await ai.speak(text: "Hello", revision: 3)
            Issue.record("Sent without voice opt-in")
        } catch let failure as AIFailure { #expect(failure.kind == .permission) }
        let consent = try await ai.apply(.voice(voice), revision: 3)
        let before = await transport.requests()
        #expect(before.isEmpty)
        try await ai.speak(text: "Hello", revision: consent.revision)
        let revoked = try await ai.apply(.voice(nil), revision: consent.revision)
        #expect(revoked.voice == nil)
        do {
            try await ai.speak(text: "Hello", revision: consent.revision)
            Issue.record("Sent after revocation")
        } catch let failure as AIFailure { #expect(failure.kind == .permission) }
        let calls = await transport.requests()
        #expect(calls == [voice.vendor == .gemini ? AISpeechService.google : AISpeechService.groq])
    }
}

@Test func refusingOversizeTextAndAvoidingVoiceFallback() async throws {
    let transport = VoiceTransport(failure: true)
    let ai = try await configureVoice(transport, provider: .gemini)
    let groq = AIChange.add(vendor: .groq, secret: AISecret("gsk_" + "other"), confirmed: true, base: "", model: "")
    _ = try await ai.apply(groq, revision: 3)
    _ = try await ai.apply(.textFallback(true), revision: 4)
    let consent = try await ai.apply(.voice(.kore), revision: 5)
    for text in ["  ", String(repeating: "x", count: 1601), "AQ." + "fakeOnly", "Hello", "Hello"] {
        do {
            try await ai.speak(text: text, revision: consent.revision)
            Issue.record("Should fail closed")
        } catch let failure as AIFailure {
            #expect(failure.kind == .permission || failure.status == 503)
        }
    }
    let requests = await transport.requests()
    #expect(requests == [AISpeechService.google])
    let updated = try await ai.apply(.remove(vendor: .gemini, index: 0), revision: consent.revision)
    #expect(updated.voice == nil)
    #expect(!AIVoice.hannah.accepts(String(repeating: "x", count: 201)))
}

@Test func voiceModelsOnlyPlayCompleteBoundedWAV() throws {
    #expect(try AISpeechService.validatedPCM(voiceFixture) == voiceFixture)
    let item = ["type": "audio", "data": voiceFixture.base64EncodedString()]
    let google = try JSONSerialization.data(withJSONObject: ["steps": [["content": [item]]]])
    #expect(try AISpeechService.decode(google, voice: .kore) == voiceFixture)
    for byte in [0, 4, 8, 16, 20, 22, 24, 28, 32, 34, 36, 40] {
        var bad = voiceFixture
        bad[byte] = 255
        #expect(throws: AIFailure(.audio)) { try AISpeechService.validatedPCM(bad) }
    }
    #expect(throws: AIFailure(.audio)) { try AISpeechService.validatedPCM(Data(count: AISpeechService.maxAudio + 1)) }
}
