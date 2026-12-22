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

/// Answers per provider and records only which provider was asked.
private actor SampleTransport: AIHTTPTransport {
    private(set) var asked = [AIVendor]()
    var groqStatus = 200
    var googleStatus = 200
    func set(groq: Int, google: Int) { groqStatus = groq; googleStatus = google }

    func send(_ request: URLRequest) async throws -> AIHTTPReply {
        switch request.url?.absoluteString {
        case AISpeechService.groq:
            asked.append(.groq)
            return AIHTTPReply(status: groqStatus, data: groqStatus == 200 ? voiceFixture : Data(), retryAfter: "3600")
        case AISpeechService.google:
            asked.append(.gemini)
            let body = try JSONSerialization.data(withJSONObject: ["output_audio": ["data": voiceFixture.base64EncodedString()]])
            return AIHTTPReply(status: googleStatus, data: googleStatus == 200 ? body : Data())
        default:
            asked.append(.router)  // Stands for any text request.
            let reply = ["choices": [["message": ["content": "Hello"]]]]
            return AIHTTPReply(status: 200, data: try JSONSerialization.data(withJSONObject: reply))
        }
    }
}

private func sampleAI(_ transport: SampleTransport, vendors: [AIVendor]) async throws -> PersonalAI {
    let ai = PersonalAI(transport: transport, clock: AIClockFixture(), player: VoicePlayer())
    for vendor in vendors {
        let key = AISecret((vendor == .groq ? "gsk_" : "AQ.") + "fakeOnly")
        let now = await ai.snapshot().revision
        _ = try await ai.apply(.add(vendor: vendor, secret: key, confirmed: true, base: "", model: ""), revision: now)
    }
    _ = try await ai.apply(.primary(vendors.first ?? .gemini), revision: await ai.snapshot().revision)
    _ = try await ai.apply(.enabled(true), revision: await ai.snapshot().revision)
    return ai
}

@Test func lessonSamplesUseGroqThenGeminiAndNeverRepeatAPaidRequest() async throws {
    let transport = SampleTransport()
    let ai = try await sampleAI(transport, vendors: [.gemini, .groq])
    #expect(await ai.snapshot().sampleVoices == [.hannah, .kore])
    #expect(try await ai.sampleAudio("Where can I check in?") == voiceFixture)
    #expect(try await ai.sampleAudio("Where can I check in?") == voiceFixture)
    #expect(await transport.asked == [.groq], "The second listen is served from memory")

    await transport.set(groq: 503, google: 200)
    #expect(try await ai.sampleAudio("Here is my passport.") == voiceFixture)
    #expect(await transport.asked == [.groq, .groq, .gemini])
    // Groq is back, but this sentence was already heard: ask nobody again.
    #expect(try await ai.sampleAudio("Here is my passport.") == voiceFixture)
    #expect(await transport.asked.count == 3)

    // Longer than Orpheus accepts: ask Gemini directly instead of failing first.
    _ = try await ai.sampleAudio(String(repeating: "a", count: 201))
    #expect(await transport.asked.last == .gemini)

    let only = SampleTransport()
    let gemini = try await sampleAI(only, vendors: [.gemini])
    _ = try await gemini.sampleAudio("Hello")
    #expect(await only.asked == [.gemini])
}

@Test func lessonSamplesStopWithAIAndDoNotPauseTextOnTheSameKey() async throws {
    let transport = SampleTransport()
    let ai = try await sampleAI(transport, vendors: [.groq])
    await transport.set(groq: 429, google: 200)
    await #expect(throws: AIFailure.self) { try await ai.sampleAudio("Hello") }
    try await ai.probe(revision: await ai.snapshot().revision)
    #expect(await transport.asked == [.groq, .router], "A used-up voice quota leaves text AI working")

    let off = try await ai.apply(.enabled(false), revision: await ai.snapshot().revision)
    #expect(off.sampleVoices.isEmpty)
    await #expect(throws: AIFailure(.disabled)) { try await ai.sampleAudio("Hello") }
    #expect(await transport.asked.count == 2, "Nothing is sent while AI is off")
}
