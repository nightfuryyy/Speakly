import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SpeaklyCore
@testable import SpeaklyServices
@testable import SpeaklyFeatures
import Testing

private func sampleTake(rate: Int = 16_000, frames: Int = 4_000, silent: Bool = false) -> Data {
    var bytes = Data()
    func ascii(_ text: String) { bytes.append(contentsOf: text.utf8) }
    func put<T: FixedWidthInteger>(_ n: T) {
        var value = n.littleEndian
        withUnsafeBytes(of: &value) { bytes.append(contentsOf: $0) }
    }
    ascii("RIFF"); put(UInt32(36 + frames * 2)); ascii("WAVEfmt ")
    put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate))
    put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16)); ascii("data"); put(UInt32(frames * 2))
    bytes.append(Data(repeating: silent ? 0 : 3, count: frames * 2))
    return bytes
}

private let intendedLine = "Choose a small table."
private let recognizedLine = "Choose a small chair."
private let cloudStubText = #"{"meaning":"Check the last word.","suggestion":"Try the sentence again.","focus":"chair","pronunciation":"stress","usage":""}"#
private let asrStub = AIHTTPReply(status: 200, data: Data(#"{"steps":[{"content":[{"text":"Choose a small chair.","annotations":[{"type":"word_info","text":"chair","start_offset":"0.2s","end_offset":"0.6s"}]}]}]}"#.utf8))
private let whisperStub = AIHTTPReply(status: 200, data: Data(#"{"text":"Choose a small chair.","words":[{"word":"chair","start":0.2,"end":0.6}]}"#.utf8))
private let temporaryError = AIHTTPReply(status: 503, data: Data())

private func reviewReply(_ vendor: AIVendor) throws -> AIHTTPReply {
    let body: [String: Any]
    if vendor == .gemini {
        body = ["candidates": [["content": ["parts": [["text": cloudStubText]]]]]]
    } else {
        body = ["choices": [["message": ["content": cloudStubText]]]]
    }
    return AIHTTPReply(status: 200, data: try JSONSerialization.data(withJSONObject: body))
}

// Retain only the request evidence needed by the test; never include auth values.
private struct CapturedCloud: Sendable {
    let endpoint: String
    let seconds: Int
    let google: Bool
    let bearer: Bool
    let usedSecondFixture: Bool
    let audio: Bool
    let target: Bool
    let transcript: Bool
    let transcribeBody: Bool
    init(_ request: URLRequest) {
        endpoint = request.url?.absoluteString ?? ""
        seconds = Int(request.timeoutInterval)
        google = request.value(forHTTPHeaderField: "x-goog-api-key") != nil
        usedSecondFixture = request.value(forHTTPHeaderField: "x-goog-api-key") == ("AQ." + "secondfixture")
        bearer = request.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Bearer ") == true
        let raw = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
        audio = raw.contains("recording.wav") || raw.contains("mime_type") || raw.contains("inlineData")
        target = raw.contains(intendedLine)
        transcript = raw.contains(recognizedLine)
        transcribeBody = raw.contains("verbatim") && raw.contains("gemini-transcribe-1") && raw.contains("en-US") ||
            raw.contains("whisper-large-v3-turbo") && raw.contains("verbose_json") && raw.contains("timestamp_granularities[]")
    }
}

private actor CloudStub: AIHTTPTransport {
    private var results: [AIHTTPReply]
    private var records = [CapturedCloud]()
    private let latency: AIClockFixture?
    init(_ results: [AIHTTPReply], latency: AIClockFixture? = nil) {
        self.results = results
        self.latency = latency
    }
    func all() -> [CapturedCloud] { records }
    func send(_ request: URLRequest) async throws -> AIHTTPReply {
        records.append(CapturedCloud(request))
        if let latency {
            try await latency.sleep(milliseconds: Int(min(40, request.timeoutInterval) * 1_000))
        }
        guard !results.isEmpty else { throw AIFailure(.permission) }
        return results.removeFirst()
    }
}

private func reviewClient(_ mock: any AIHTTPTransport, backup: Bool = false,
                          primary: AIVendor = .gemini, clock: AIClockFixture = AIClockFixture()) async throws
    -> (PersonalAI, AIState) {
    let ai = PersonalAI(transport: mock, clock: clock)
    var state = await ai.snapshot()
    let changes: [AIChange] = [
        .add(vendor: .gemini, secret: AISecret("AQ." + "testrecording"), confirmed: true, base: "", model: ""),
        .add(vendor: .groq, secret: AISecret("gsk_" + "testrecording"), confirmed: true, base: "", model: ""),
        .primary(primary), .enabled(true)
    ]
    for change in changes { state = try await ai.apply(change, revision: state.revision) }
    if primary == .gemini {
        state = try await ai.apply(.textFallback(true), revision: state.revision)
        if backup { state = try await ai.apply(.recordingFallback(true), revision: state.revision) }
    }
    return (ai, state)
}

private func submitTake(_ ai: PersonalAI, _ state: AIState, take: Data = sampleTake()) async throws -> CloudFeedback {
    guard let grant = CloudApproval(state: state, confirmed: true) else { throw AIFailure(.permission) }
    return try await ai.reviewRecording(audio: take, target: intendedLine, english: true, approval: grant) { _ in }
}

@Test func acceptOnlyBoundedAudibleMonoPCMBeforeNetwork() async throws {
    let mock = CloudStub([])
    let (ai, state) = try await reviewClient(mock, backup: true)
    #expect(CloudApproval(state: state, confirmed: false) == nil)
    #expect(try ReviewWave.validate(sampleTake(), ready: true) == 16_000)
    var stereo = sampleTake(); stereo[22] = 2
    var wrongLength = sampleTake(); wrongLength.append(0)
    var floating = sampleTake(); floating[20] = 3
    for data in [Data(), stereo, wrongLength, floating, sampleTake(frames: 3_999),
                 sampleTake(frames: 720_001), sampleTake(silent: true)] {
        await #expect(throws: AIFailure(.audio)) { _ = try await submitTake(ai, state, take: data) }
    }
    let revoked = try await ai.apply(.remove(vendor: .groq, index: 0), revision: state.revision)
    #expect(!revoked.recordingFallback)
    await #expect(throws: AIFailure(.permission)) { _ = try await submitTake(ai, state) }
    let calls = await mock.all()
    #expect(calls.isEmpty)
}

@Test func primaryGoogleHearsTakeButRecognizerGetsNoHint() async throws {
    let mock = CloudStub([asrStub, try reviewReply(.gemini)])
    let (ai, state) = try await reviewClient(mock)
    let review = try await submitTake(ai, state)
    let calls = await mock.all()
    try #require(calls.count == 2)
    #expect(calls[0].endpoint == AISpeechService.google)
    #expect(calls[0].transcribeBody && !calls[0].target && !calls[0].transcript && calls[0].seconds == 50)
    #expect(calls[1].target && calls[1].transcript && calls[1].seconds == 45)
    #expect(calls.allSatisfy { $0.google && !$0.bearer && $0.audio })
    #expect(review.transcript == recognizedLine && review.provider == .gemini && !review.textOnly)
    #expect(review.focus == "chair" && !review.pronunciation.isEmpty && review.usage.isEmpty)
}

@Test func primaryGroqUsesMultipartWhisperAndTextOnlyCoaching() async throws {
    let mock = CloudStub([whisperStub, try reviewReply(.groq)])
    let (ai, state) = try await reviewClient(mock, primary: .groq)
    let review = try await submitTake(ai, state)
    let calls = await mock.all()
    try #require(calls.count == 2)
    #expect(calls[0].endpoint == CloudWire.groqASR && calls[0].transcribeBody && calls[0].audio && !calls[0].target)
    #expect(!calls[1].audio && calls[1].target && calls[1].transcript)
    #expect(calls.allSatisfy { !$0.google && $0.bearer })
    #expect(review.provider == .groq && review.textOnly && review.pronunciation.isEmpty && review.focus.isEmpty)
}

@Test func authorizedHandoffSendsAudioOnlyUntilTranscript() async throws {
    let mock = CloudStub([temporaryError, whisperStub, try reviewReply(.groq)])
    let (ai, state) = try await reviewClient(mock, backup: true)
    let review = try await submitTake(ai, state)
    let calls = await mock.all()
    #expect(calls.map(\.audio) == [true, true, false])
    #expect(calls.map(\.bearer) == [false, true, true])
    #expect(calls.map(\.target) == [false, false, true])
    #expect(review.provider == .groq && review.pronunciation.isEmpty)
}

@Test func finalGeminiUsesOnlyTextAndHonorsLongerRetryAfter() async throws {
    let limit = AIHTTPReply(status: 429, data: Data(), retryAfter: "11")
    let mock = CloudStub([asrStub, temporaryError, limit, temporaryError, try reviewReply(.gemini)])
    let timer = AIClockFixture()
    let (ai, state) = try await reviewClient(mock, backup: true, clock: timer)
    let result = try await submitTake(ai, state)
    let calls = await mock.all()
    #expect(calls.map(\.audio) == [true, true, false, false, false])
    #expect(calls.map(\.google) == [true, true, false, false, true])
    #expect(timer.milliseconds == 11_000 && result.textOnly && result.pronunciation.isEmpty)
}

@Test func textGrantAloneNeverAllowsRecordingRecovery() async throws {
    let mock = CloudStub([temporaryError])
    let (ai, state) = try await reviewClient(mock)
    #expect(state.textFallback && !state.recordingFallback)
    await #expect(throws: AIFailure.self) { _ = try await submitTake(ai, state) }
    let calls = await mock.all()
    #expect(calls.count == 1 && calls.first?.google == true)
}

@Test func rejectMalformedOrCredentialEchoBeforeHandoff() async throws {
    for raw in [
        #"{"output_text":"   "}"#,
        #"{"outputs":[{"text":"x","annotations":[{"type":"word_info","text":"hello","start_offset":"2s","end_offset":"1s"}]}]}"#,
        #"{"output_text":"AQ.\u0074estrecording"}"#,
        #"{"output_text":"\u200c"}"#
    ] {
        let mock = CloudStub([AIHTTPReply(status: 200, data: Data(raw.utf8))])
        let (ai, state) = try await reviewClient(mock, backup: true)
        await #expect(throws: AIFailure(.schema)) { _ = try await submitTake(ai, state) }
        let calls = await mock.all()
        #expect(calls.count == 1)
    }
}

#if canImport(AVFoundation)
@Test func deviceRatesConvertBeforeSubmission() async throws {
    for rate in [8_000, 16_000, 24_000, 44_100, 48_000, 96_000] {
        let input = sampleTake(rate: rate, frames: rate)
        let data = try await ReviewWaveConversion.prepare(input)
        #expect(try ReviewWave.validate(data, ready: true) == 16_000)
        #expect(abs(data.count - 32_044) < 512)
    }
}
#endif


@Test func newRecordingBypassesCooledIndependentSlotBeforePinningWithoutGroqLeak() async throws {
    let hold = AIHTTPReply(status: 429, data: Data(), retryAfter: "90")
    let mock = CloudStub([hold, whisperStub, try reviewReply(.groq), asrStub, try reviewReply(.gemini),
                          asrStub, try reviewReply(.gemini)])
    let (ai, initial) = try await reviewClient(mock)
    var state = try await ai.apply(.add(vendor: .gemini, secret: AISecret("AQ." + "secondfixture"),
                                         confirmed: true, base: "", model: ""), revision: initial.revision)
    state = try await ai.apply(.independent(.gemini, true), revision: state.revision)
    state = try await ai.apply(.recordingFallback(true), revision: state.revision)
    let first = try await submitTake(ai, state)
    let second = try await submitTake(ai, state)
    // Cursor is back at A. Its independent 429 must not cause an
    // unnecessary handoff to another provider while B remains available.
    let third = try await submitTake(ai, state)
    let requests = await mock.all()
    #expect(first.provider == .groq && second.provider == .gemini && third.provider == .gemini)
    #expect(requests.map(\.bearer) == [false, true, true, false, false, false, false])
    #expect(requests.map(\.usedSecondFixture) == [false, false, false, true, true, true, true])
}

@Test func sharedQuotaNeverAttemptsAnotherRecordingKeyDuringCooldown() async throws {
    let mock = CloudStub([AIHTTPReply(status: 429, data: Data(), retryAfter: "90")])
    let (ai, initial) = try await reviewClient(mock)
    let state = try await ai.apply(.add(vendor: .gemini, secret: AISecret("AQ." + "secondfixture"),
                                        confirmed: true, base: "", model: ""), revision: initial.revision)
    for _ in 0..<2 {
        await #expect(throws: AIFailure.self) { _ = try await submitTake(ai, state) }
    }
    let requests = await mock.all()
    #expect(requests.count == 1)
}


@MainActor
@Test func completedCloudResultSurvivesPlaybackButNotConsentRevocation() async throws {
    let mock = CloudStub([asrStub, try reviewReply(.gemini)])
    let (client, state) = try await reviewClient(mock)
    let model = try await practiceFixtureForReview(sampleTake())
    let request = RecordingRequestState()
    request.refresh(state)
    let grant = try #require(CloudApproval(state: state, confirmed: true))
    let id = try #require(model.shareableTakeID)
    request.start(client: client, target: intendedLine, english: true,
                  grant: grant, model: model, takeID: UUID())
    await request.waitForUpdates()
    let none = await mock.all()
    #expect(none.isEmpty)
    request.start(client: client, target: intendedLine, english: true,
                  grant: grant, model: model, takeID: id)
    await request.waitForUpdates()
    #expect(request.result?.transcript == recognizedLine)
    // The comparison panel and local playback unmount only the request UI.
    request.stop()
    request.refresh(state)
    #expect(request.result?.transcript == recognizedLine)
    let prior = await mock.all()
    #expect(prior.count == 2)
    let disabled = try await client.apply(.enabled(false), revision: state.revision)
    request.refresh(disabled)
    #expect(request.result == nil)
    let calls = await mock.all()
    #expect(calls.count == 2)
}

@Test func finalCallCannotOutliveOneEndToEndRecordingBudget() async throws {
    let clock = AIClockFixture()
    let mock = CloudStub([temporaryError, whisperStub, try reviewReply(.groq)], latency: clock)
    let (client, state) = try await reviewClient(mock, backup: true, clock: clock)
    await #expect(throws: AIFailure(.timeout)) { _ = try await submitTake(client, state) }
    let calls = await mock.all()
    #expect(calls.map(\.seconds) == [50, 50, 40])
    #expect(clock.milliseconds == 120_000)
}

@Test func localSoundScoringRejectsSilenceAndLongTakesWithoutSendingAudio() async throws {
    let sample = sampleTake(frames: 480_000)
    let pcm = try await ReviewWaveConversion.localPCM(sample)
    #expect(pcm == Data(sample.dropFirst(44)))
    await #expect(throws: AIFailure.self) { try await ReviewWaveConversion.localPCM(sampleTake(silent: true)) }
    await #expect(throws: AIFailure.self) { try await ReviewWaveConversion.localPCM(sampleTake(frames: 480_001)) }
}
