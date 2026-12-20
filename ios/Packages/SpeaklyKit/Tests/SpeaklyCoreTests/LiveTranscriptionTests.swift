import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SpeaklyCore
@testable import SpeaklyServices
import Testing

private actor TokenProvider: AIHTTPTransport {
    private let reply: AIHTTPReply
    private(set) var calls = 0
    private(set) var contract = false

    init(status: Int = 200) {
        reply = AIHTTPReply(status: status, data: Data(#"{"name":"auth_tokens/synthetic.single-use"}"#.utf8))
    }

    func send(_ request: URLRequest) async throws -> AIHTTPReply {
        calls += 1
        let settings = try JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any]
        let setup = settings?["bidiGenerateContentSetup"] as? [String: Any]
        contract = request.httpMethod == "POST" && request.url?.absoluteString == LiveWire.tokenRoute &&
            request.url?.query == nil && request.value(forHTTPHeaderField: "x-goog-api-key") != nil &&
            request.value(forHTTPHeaderField: "Authorization") == nil &&
            settings?["uses"] as? Int == 1 && setup?["model"] as? String == "models/" + LiveWire.model
        return reply
    }
}

private actor LiveStub: LiveSocket {
    enum Behavior: Sendable { case succeed, stallSetup, stallFinal, draftOnly, echoSecret }
    let behavior: Behavior
    private var setupRead = false
    private var draftRead = false
    private var finalRead = false
    private(set) var opened = false
    private(set) var closed = false
    private(set) var controls = [String]()

    init(_ behavior: Behavior = .succeed) { self.behavior = behavior }
    func open(_ ticket: AISecret) async throws {
        let request = try LiveWire.connect(ticket)
        guard request.url?.absoluteString == LiveWire.socketRoute, request.url?.query == nil,
              request.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Token auth_tokens/") == true,
              request.value(forHTTPHeaderField: "x-goog-api-key") == nil
        else { throw AIFailure(.permission) }
        opened = true
    }

    func send(_ bytes: Data) async throws {
        guard opened, !closed, let packet = try JSONSerialization.jsonObject(with: bytes) as? [String: Any]
        else { throw AIFailure(.schema) }
        if let setup = packet["setup"] as? [String: Any] {
            guard setup["model"] as? String == "models/" + LiveWire.model else { throw AIFailure(.model) }
            controls.append("setup")
        } else if let input = packet["realtimeInput"] as? [String: Any], setupRead {
            if input["audioStreamEnd"] as? Bool == true { controls.append("end") }
            else if let audio = input["audio"] as? [String: String], audio["mimeType"] == "audio/pcm;rate=16000" {
                controls.append("audio")
            } else { throw AIFailure(.schema) }
        } else { throw AIFailure(.schema) }
    }

    func receive() async throws -> Data? {
        if !setupRead && behavior != .stallSetup {
            setupRead = true
            return Data(#"{"setupComplete":{}}"#.utf8)
        }
        while !closed && (!controls.contains("end") || behavior == .stallFinal) {
            try await Task.sleep(for: .milliseconds(1))
        }
        if closed { throw AIFailure(.cancelled) }
        if !draftRead {
            draftRead = true
            return Data(#"{"serverContent":{"interimInputTranscription":{"text":"Hello rose"}}}"#.utf8)
        }
        if !finalRead && behavior != .draftOnly {
            finalRead = true
            if behavior == .echoSecret {
                return Data(#"{"serverContent":{"inputTranscription":{"text":"AQ.\u006DocksOnly"}}}"#.utf8)
            }
            return Data(#"{"serverContent":{"inputTranscription":{"text":"Hello, Rosa."}}}"#.utf8)
        }
        return nil
    }

    func close() { closed = true }
}

// Expedite exactly one deadline. Tests never contact real endpoints or sleep
// for an actual setup/final window.
private struct LiveTimer: AITime {
    let fast: Int
    init(_ fast: Int = 0) { self.fast = fast }
    private let time = SystemAITime()
    func monotonicSeconds() -> TimeInterval { time.monotonicSeconds() }
    func now() -> Date { Date() }
    func sleep(milliseconds: Int) async throws {
        try await Task.sleep(for: .milliseconds(milliseconds == fast ? 15 : milliseconds))
    }
}

private func makeLiveClient(provider: TokenProvider, timeout: Int = 0) async throws -> (PersonalAI, AIState, LiveInput) {
    let ai = PersonalAI(transport: provider, clock: LiveTimer(timeout))
    let add = AIChange.add(vendor: .gemini, secret: AISecret("AQ." + "mocksOnly"),
                           confirmed: true, base: "", model: "")
    let keyed = try await ai.apply(add, revision: 0)
    let active = try await ai.apply(.enabled(true), revision: keyed.revision)
    let input = try #require(LiveInput(state: active, confirmedLiveSending: true, exercise: .sentence))
    return (ai, active, input)
}

private func oneFrame(_ input: LiveInput) async {
    do {
        try await input.appendPCM(Data(repeating: 1, count: 1_600), sampleRate: 16_000, channels: 1)
        try await input.finish()
    } catch {
        Issue.record("Expected a live frame")
        await input.abort()
    }
}

@Test func liveOneShotNeverPromotesDraftOrUsesKeyInURL() async throws {
    let provider = TokenProvider()
    let (ai, _, input) = try await makeLiveClient(provider: provider)
    let socket = LiveStub()
    let final = try await ai.runLive(input, socket: socket, permitted: { true }) { event in
        if event == .listening { await oneFrame(input) }
    }
    #expect(final == "Hello, Rosa.")
    let contract = await provider.contract
    let actions = await socket.controls
    let closed = await socket.closed
    #expect(contract && closed && actions == ["setup", "audio", "end"])
    await #expect(throws: AIFailure(.permission)) {
        _ = try await ai.runLive(input, socket: LiveStub(), permitted: { true }, update: { _ in })
    }
    let count = await provider.calls
    #expect(count == 1)
}

@Test func liveRequiresExplicitGrantAndFreshForegroundRoute() async throws {
    let provider = TokenProvider()
    let (ai, state, input) = try await makeLiveClient(provider: provider)
    #expect(LiveInput(state: state, confirmedLiveSending: false, exercise: .reading) == nil)
    #expect(input.seconds == 45)
    #expect(LiveInput(state: state, confirmedLiveSending: true, exercise: .interview)?.seconds == 90)
    await #expect(throws: AIFailure(.permission)) {
        _ = try await ai.runLive(input, socket: LiveStub(), permitted: { false }, update: { _ in })
    }
    _ = try await ai.apply(.enabled(false), revision: state.revision)
    await #expect(throws: AIFailure(.permission)) {
        _ = try await ai.runLive(input, socket: LiveStub(), permitted: { true }, update: { _ in })
    }
    let count = await provider.calls
    #expect(count == 0)
}

@Test func liveBufferIncludesInFlightFrameAndFailsClosedOnOverrun() async throws {
    let (_, _, input) = try await makeLiveClient(provider: TokenProvider())
    try await input.claim(cancel: {})
    try await input.activate()
    let frame = Data(repeating: 0xff, count: LiveInput.maximumFrameBytes)
    let size = LiveInput.budget(frame.count)
    let count = LiveInput.maximumWireBytes / size
    #expect(try LiveWire.packet(frame).count <= size)
    for _ in 0..<count { try await input.appendPCM(frame, sampleRate: 16_000, channels: 1) }
    _ = try await input.next()
    let before = await input.reservedBytes
    #expect(before == size * count && before <= LiveInput.maximumWireBytes)
    await #expect(throws: AIFailure(.network)) {
        try await input.appendPCM(frame, sampleRate: 16_000, channels: 1)
    }
    let after = await input.reservedBytes
    #expect(after == 0)
}

@Test func liveRejectsWrongPCMAndRedirectOrRelayTickets() async throws {
    let (_, _, input) = try await makeLiveClient(provider: TokenProvider())
    try await input.claim(cancel: {})
    try await input.activate()
    await #expect(throws: AIFailure(.audio)) {
        try await input.appendPCM(Data(repeating: 0, count: 21), sampleRate: 44_100, channels: 2)
    }
    for raw in [#"{"name":"auth_tokens/abc\r\nAnother: 1"}"#, #"{"liveTicket":"abc"}"#,
                #"{"name":"https://example.invalid/my-token"}"#, #"{"name":"auth_tokens/abc?leak=true"}"#] {
        #expect(throws: AIFailure(.schema)) { _ = try LiveWire.ticket(Data(raw.utf8), rejecting: []) }
    }
}

@Test func liveCancellationDoesNotFinishOrReplay() async throws {
    let provider = TokenProvider()
    let (ai, _, input) = try await makeLiveClient(provider: provider)
    let socket = LiveStub()
    await #expect(throws: AIFailure(.cancelled)) {
        _ = try await ai.runLive(input, socket: socket, permitted: { true }) { event in
            if event == .listening { await input.abort() }
        }
    }
    let actions = await socket.controls
    let closed = await socket.closed
    #expect(closed && actions == ["setup"])
}

@Test func liveKeyRemovalClosesActiveSocket() async throws {
    let (ai, state, input) = try await makeLiveClient(provider: TokenProvider())
    let socket = LiveStub()
    await #expect(throws: AIFailure(.cancelled)) {
        _ = try await ai.runLive(input, socket: socket, permitted: { true }) { event in
            if event == .listening {
                _ = try? await ai.apply(.remove(vendor: .gemini, index: 0), revision: state.revision)
            }
        }
    }
    let closed = await socket.closed
    let actions = await socket.controls
    #expect(closed && !actions.contains("audio"))
}

@Test func liveOnlyStableFinalAndNoCredentialEcho() async throws {
    for behavior: LiveStub.Behavior in [.draftOnly, .echoSecret] {
        let (ai, _, input) = try await makeLiveClient(provider: TokenProvider())
        let socket = LiveStub(behavior)
        await #expect(throws: AIFailure.self) {
            _ = try await ai.runLive(input, socket: socket, permitted: { true }) { event in
                if event == .listening { await oneFrame(input) }
            }
        }
        let closed = await socket.closed
        #expect(closed)
    }
}

@Test func liveSetupAndFinalDeadlinesCloseSocketWithoutAutomaticRetry() async throws {
    for (behavior, timeout) in [(LiveStub.Behavior.stallSetup, 13_000), (.stallFinal, 5_500)] {
        let provider = TokenProvider()
        let (ai, _, input) = try await makeLiveClient(provider: provider, timeout: timeout)
        let socket = LiveStub(behavior)
        await #expect(throws: AIFailure(.timeout)) {
            _ = try await ai.runLive(input, socket: socket, permitted: { true }) { event in
                if event == .listening { await oneFrame(input) }
            }
        }
        let closed = await socket.closed
        let count = await provider.calls
        #expect(closed && count == 1)
    }
}

@Test func liveThrottleNeverOpensSocketOrFallsBack() async throws {
    let provider = TokenProvider(status: 429)
    let (ai, state, input) = try await makeLiveClient(provider: provider)
    let second = try #require(LiveInput(state: state, confirmedLiveSending: true, exercise: .sentence))
    for grant in [input, second] {
        let socket = LiveStub()
        await #expect(throws: AIFailure.self) {
            _ = try await ai.runLive(grant, socket: socket, permitted: { true }, update: { _ in })
        }
        let opened = await socket.opened
        #expect(!opened)
    }
    let count = await provider.calls
    #expect(count == 1)
}

@Test func liveMicrophoneProducesBoundedContiguousPacketsAcrossInputRates() throws {
    for hz: UInt32 in [8000, 16000, 44100, 48000] {
        let capture = try LiveFrames(rate: hz)
        var sent = 0
        for _ in 0..<10 {
            let samples = [Float](repeating: 0.25, count: Int(hz / 10))
            samples.withUnsafeBufferPointer { raw in
                if let first = raw.baseAddress { capture.append(first, count: UInt32(samples.count), stride: 1) }
            }
            let bytes = try capture.read(after: sent)
            #expect(bytes.count == 3200)
            #expect(bytes.first != 0)
            sent += bytes.count / 2
            #expect(try capture.read(after: sent).isEmpty)
        }
        #expect(sent == 16000)
    }
}
