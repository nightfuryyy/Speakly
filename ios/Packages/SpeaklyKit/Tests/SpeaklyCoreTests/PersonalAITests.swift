import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SpeaklyCore
@testable import SpeaklyServices
import Testing

private func aiResponse(_ status: Int, _ text: String = "{}", after: String? = nil) -> AIHTTPReply {
    AIHTTPReply(status: status, data: Data(text.utf8), retryAfter: after)
}

private let okGemini = aiResponse(200, #"{"candidates":[{"content":{"parts":[{"thought":true,"text":"ignore"},{"text":"Hello"}]}}]}"#)
private let okChat = aiResponse(200, #"{"choices":[{"message":{"content":"Hello"}}]}"#)
private let sampleGoogle = "AQ." + "testOnly"
private let sampleGroq = "gsk_" + "testOnly"

private actor TestHTTP: AIHTTPTransport {
    struct Call: Sendable {
        let origin: String
        let path: String
        let authorized: Bool
        let cleanText: Bool
    }
    private var results: [AIHTTPReply]
    private var calls = [Call]()
    init(_ sequence: [AIHTTPReply]) { results = sequence }
    func send(_ request: URLRequest) async throws -> AIHTTPReply {
        let origin = request.url?.host ?? ""
        let path = request.url?.path ?? ""
        let google = request.value(forHTTPHeaderField: "x-goog-api-key")
        let bearer = request.value(forHTTPHeaderField: "Authorization")
        let authorized = origin == "generativelanguage.googleapis.com"
            ? (google != nil && bearer == nil) : (bearer != nil && google == nil)
        let body = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
        let clean = !body.contains("inlineData") && !body.contains("audio/wav") &&
            !body.contains(sampleGoogle) && !body.contains(sampleGroq)
        calls.append(Call(origin: origin, path: path, authorized: authorized, cleanText: clean))
        guard !results.isEmpty else { throw AIFailure(.schema) }
        return results.removeFirst()
    }
    func sequence() -> [Call] { calls }
}

@discardableResult
private func configureAI(_ ai: PersonalAI, _ change: AIChange) async throws -> AIState {
    let state = await ai.snapshot()
    return try await ai.apply(change, revision: state.revision)
}

private func setupAI(_ client: any AIHTTPTransport, fallback: Bool = false,
                     clock: AIClockFixture = AIClockFixture()) async throws -> PersonalAI {
    let ai = PersonalAI(transport: client, clock: clock)
    try await configureAI(ai, .add(vendor: .gemini, secret: AISecret(sampleGoogle),
                                   confirmed: true, base: "", model: ""))
    try await configureAI(ai, .add(vendor: .groq, secret: AISecret(sampleGroq),
                                   confirmed: true, base: "", model: ""))
    try await configureAI(ai, .enabled(true))
    if fallback { try await configureAI(ai, .textFallback(true)) }
    return ai
}

private func exercise(_ ai: PersonalAI) async throws -> AITextResult {
    let state = await ai.snapshot()
    return try await ai.generate(system: "Teach English.", user: "An example.", revision: state.revision)
}

@Test func personalAIRestrictsEndpointsAndBinding() throws {
    for base in ["https://api.openai.com/v1", "https://region.openai.azure.com",
                 "https://api.groq.com.evil.example/openai/v1", "https://user@api.deepseek.com",
                 "https://api.deepseek.com:4040", "https://api.deepseek.com?x",
                 "http://api.deepseek.com", "https://127.0.0.1", "https://api.deepseek.com/../private"] {
        #expect(AIContract.compatibleBase(base) == nil)
    }
    #expect(AIContract.compatibleBase("https://api.deepseek.com/chat/completions/") == "https://api.deepseek.com")
    #expect(!AIContract.accepts(sampleGoogle, vendor: .groq))
    #expect(!AIContract.accepts(sampleGroq, vendor: .compatible, base: "https://api.deepseek.com"))
    #expect(!AIContract.accepts("sk-proj-" + "test", vendor: .compatible, base: "https://api.deepseek.com"))
    #expect(!AIContract.accepts("server-gemini-1", vendor: .gemini))
    #expect(!AIContract.validModel("model\nAuthorization:"))
    #expect(String(reflecting: AISecret(sampleGroq)) == "<redacted>")
    let key = AICredential(origin: "api.groq.com", secret: AISecret(sampleGroq))
    let gemini = try AITarget(vendor: .gemini, state: AIState())
    #expect(throws: AIFailure(.key)) {
        try key.request(target: gemini, action: .probe, seconds: 15)
    }
}

@Test func personalAIHonorsGlobalAndProjectCooldownOnProbeAndReentry() async throws {
    let clock = AIClockFixture()
    let wire = TestHTTP([aiResponse(429, #"{"error":{"details":[{"retryDelay":"60.1s"}]}}"#, after: "24"), okGemini])
    let ai = try await setupAI(wire, clock: clock)
    for n in 0...2 {
        do {
            let state = await ai.snapshot()
            if n == 0 { _ = try await exercise(ai) }
            else { try await ai.probe(revision: state.revision) }
            Issue.record("Cooldown ignored")
        } catch let error as AIFailure {
            #expect(error.status == 429)
            #expect(error.retrySeconds == 61)
        }
        if n == 1 {
            try await configureAI(ai, .remove(vendor: .gemini, index: 0))
            try await configureAI(ai, .add(vendor: .gemini, secret: AISecret(sampleGoogle),
                                           confirmed: true, base: "", model: ""))
        }
    }
    let before = await wire.sequence()
    #expect(before.count == 1)
    try await clock.sleep(milliseconds: 61_000)
    let reply = try await exercise(ai)
    #expect(reply.text == "Hello")
}

@Test func personalAITextFallbackHasTwoGeminiAttemptsThenGroq() async throws {
    let wire = TestHTTP([aiResponse(503), aiResponse(503), okChat])
    let ai = try await setupAI(wire, fallback: true)
    let result = try await exercise(ai)
    #expect(result.provider == .groq)
    let calls = await wire.sequence()
    #expect(calls.map(\.origin) == ["generativelanguage.googleapis.com", "generativelanguage.googleapis.com", "api.groq.com"])
    #expect(calls.first?.path != calls.dropFirst().first?.path)
    #expect(calls.allSatisfy { $0.cleanText && $0.authorized })
}

@Test func personalAIIndependentProjectAndGlobalThrottling() async throws {
    for global in [true, false] {
        let raw = global ? #"{"error":{"message":"Rate limit"}}"# : "{}"
        let wire = TestHTTP([aiResponse(429, raw), okGemini])
        let ai = try await setupAI(wire)
        try await configureAI(ai, .add(vendor: .gemini, secret: AISecret(sampleGoogle + "B"),
                                       confirmed: true, base: "", model: ""))
        try await configureAI(ai, .independent(.gemini, true))
        do {
            _ = try await exercise(ai)
            #expect(!global)
        } catch let error as AIFailure {
            #expect(global && error.scope == .global)
        }
        let sends = await wire.sequence()
        #expect(sends.count == (global ? 1 : 2))
    }
}

@Test func personalAIRejectsRedirectMalformedOrBillingWithoutFallback() async throws {
    let input = [aiResponse(302), aiResponse(400), aiResponse(401), aiResponse(402),
                 aiResponse(403), aiResponse(503, #"{"error":{"reason":"billing"}}"#),
                 aiResponse(200, #"{"candidates":[{"content":{"parts":[{"text":"AQ.testOnly"}]}}]}"#)]
    for reply in input {
        let wire = TestHTTP([reply, okChat])
        let ai = try await setupAI(wire, fallback: true)
        do {
            _ = try await exercise(ai)
            Issue.record("Invalid provider response accepted")
        } catch let failure as AIFailure {
            #expect(!failure.message(english: false).contains(sampleGoogle))
        }
        let calls = await wire.sequence()
        #expect(calls.count == 1)
    }
}

@Test func personalAIRespectsRegionConsentAndSeparateRecordingPermission() async throws {
    for text in [false, true] {
        for recording in [false, true] {
            let wire = TestHTTP([aiResponse(400, #"{"error":{"message":"User location is not supported."}}"#), okChat])
            let ai = try await setupAI(wire, fallback: text)
            let settings = try await configureAI(ai, .recordingFallback(recording))
            #expect(settings.textFallback == text)
            #expect(settings.recordingFallback == recording)
            do {
                let result = try await exercise(ai)
                #expect(text && result.provider == .groq)
            } catch let error as AIFailure {
                #expect(!text && error.kind == .region)
            }
            let sequence = await wire.sequence()
            #expect(sequence.count == (text ? 2 : 1))
        }
    }
}

@Test func personalAIListingOnlyAcceptsPinnedGenerateModels() async throws {
    let page1 = aiResponse(200, #"{"models":[{"name":"models/other","supportedGenerationMethods":["generateContent"]}],"nextPageToken":"next"}"#)
    let page2 = aiResponse(200, #"{"models":[{"name":"models/gemini-3.6-flash","supportedGenerationMethods":["generateContent"]},{"name":"models/gemini-4-hydrogen","supportedGenerationMethods":["other"]}]}"#)
    let wire = TestHTTP([page1, page2])
    let ai = try await setupAI(wire)
    let state = await ai.snapshot()
    let found = try await ai.listModels(revision: state.revision)
    #expect(found == ["gemini-3.6-flash"])
    let current = await ai.snapshot()
    #expect(current.geminiModel == found.first)
    #expect(current.revision != state.revision)
    do {
        try await ai.probe(revision: state.revision)
        Issue.record("Stale probe authorized")
    } catch let error as AIFailure { #expect(error.kind == .cancelled) }
    let sent = await wire.sequence()
    #expect(sent.count == 2)
}

private actor LateHTTP: AIHTTPTransport {
    private var late: CheckedContinuation<AIHTTPReply, Never>?
    private var started: CheckedContinuation<Void, Never>?
    private var sent = 0

    func send(_ request: URLRequest) async throws -> AIHTTPReply {
        sent += 1
        if sent > 1 { return okChat }
        return await withCheckedContinuation { callback in
            late = callback
            started?.resume()
            started = nil
        }
    }
    func waitForStart() async {
        if late != nil { return }
        await withCheckedContinuation { callback in started = callback }
    }
    func finish() -> Int {
        late?.resume(returning: aiResponse(503))
        late = nil
        return sent
    }
    func count() -> Int { sent }
}

@Test func personalAIRevocationCancelsBeforeRetryEvenWithLateResult() async throws {
    let changes: [AIChange] = [.enabled(false), .textFallback(false), .remove(vendor: .gemini, index: 0), .clearAll]
    for change in changes {
        let wire = LateHTTP()
        let ai = try await setupAI(wire, fallback: true)
        let attempt = Task { try await exercise(ai) }
        await wire.waitForStart()
        try await configureAI(ai, change)
        _ = await wire.finish()
        do {
            _ = try await attempt.value
            Issue.record("Late request accepted")
        } catch let failure as AIFailure { #expect(failure.kind == .cancelled) }
        let count = await wire.count()
        #expect(count == 1)
    }
}
