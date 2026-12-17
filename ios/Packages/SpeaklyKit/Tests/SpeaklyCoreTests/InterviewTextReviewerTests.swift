import Foundation
@testable import SpeaklyCore
import Testing

private actor TypedInterviewFixture: AIClient {
    private var state: AIState
    private let output: String
    private let vendor: AIVendor
    private let invalidate: Bool
    private(set) var sent = [String]()

    init(backup: Bool = false, vendor: AIVendor = .gemini, invalidate: Bool = false,
         output: String = #"{"content":"Give a result.","usage":"","suggestion":"I checked the release."}"#) {
        var setup = AIState()
        setup.enabled = true
        setup.primary = .gemini
        setup.keyCounts = [.gemini: 1, .groq: 1]
        setup.textFallback = backup
        self.state = setup
        self.output = output
        self.vendor = vendor
        self.invalidate = invalidate
    }
    func snapshot() -> AIState { state }
    func apply(_ change: AIChange, revision: UInt64) throws -> AIState { throw InterviewError.unavailable }
    func listModels(revision: UInt64) throws -> [String] { throw InterviewError.unavailable }
    func probe(revision: UInt64) throws { throw InterviewError.unavailable }
    func speak(text: String, revision: UInt64) throws { throw InterviewError.unavailable }
    func cancel() { state.enabled = false; state.revision += 1 }
    func generate(system: String, user: String, revision: UInt64) throws -> AITextResult {
        try Task.checkCancellation()
        guard state.ready, state.revision == revision else { throw InterviewError.unavailable }
        sent.append(user)
        if invalidate { cancel() }
        return AITextResult(text: output, provider: vendor, model: state.model(for: vendor))
    }
}

private func typedReviewer(_ client: TypedInterviewFixture) async throws -> InterviewTextReviewer {
    let settings = await client.snapshot()
    return try #require(InterviewTextReviewer(client: client, settings: settings, english: false))
}

@Test func interviewTypedOnlyLeavesProfileAndPreviousAnswersOnDevice() async throws {
    var profile = InterviewProfile()
    profile.remember = true
    profile.title = "Private title"
    profile.preferences = "Private preferences"
    profile.currentJob = "Private job"
    var run = try InterviewRun(profile: profile)
    let follow = Data(#"{"content":"One example.","reply":"What improved?","translation":"Điều gì tốt hơn?"}"#.utf8)
    try run.advance(answer: "Previous answer", recorded: true, review: InterviewReview.decode(follow), askFollowUp: true)
    let raw = try run.request("Fewer issues.")
    #expect(raw.previousAnswer == "Previous answer")
    #expect(raw.typedOnly.profile == InterviewProfile())
    #expect(raw.typedOnly.previousAnswer == nil && raw.typedOnly.previousQuestion == nil)
    #expect(raw.typedOnly.track.isEmpty)
    let model = TypedInterviewFixture()
    let reviewer = try await typedReviewer(model)
    let output = try await reviewer.assess(raw)
    let feedback = try InterviewReview.decode(output)
    #expect(feedback.content == "Give a result.")
    let calls = await model.sent
    #expect(calls.count == 1)
    let object = try JSONDecoder().decode([String: String].self, from: Data(calls[0].utf8))
    #expect(object == ["question": "What improved?", "typedAnswer": "Fewer issues."])
    let notes = run.shareableNotes(english: true)
    #expect(!notes.contains("Private"))
    #expect(notes.contains("Previous answer"))
}

@Test func interviewTypedReviewerRejectsChangedSettingsBeforeOrDuringRequest() async throws {
    let request = try InterviewRun(profile: InterviewProfile()).request("I tested the release.")
    let disabled = TypedInterviewFixture()
    let stale = try await typedReviewer(disabled)
    await disabled.cancel()
    await #expect(throws: InterviewError.unavailable) { _ = try await stale.assess(request) }
    let calls = await disabled.sent
    #expect(calls.isEmpty)
    let settings = await disabled.snapshot()
    #expect(InterviewTextReviewer(client: disabled, settings: settings, english: true) == nil)
    let cancelled = TypedInterviewFixture(invalidate: true)
    let during = try await typedReviewer(cancelled)
    await #expect(throws: InterviewError.unavailable) { _ = try await during.assess(request) }
}

@Test func interviewTypedReviewerEnforcesTheDisclosedFallbackAndTextResponse() async throws {
    let request = try InterviewRun(profile: InterviewProfile()).request("I tested it.")
    let fallback = try await typedReviewer(TypedInterviewFixture(backup: true, vendor: .groq))
    #expect(fallback.provider.contains("api.groq.com"))
    _ = try await fallback.assess(request)
    let unexpected = try await typedReviewer(TypedInterviewFixture(vendor: .groq))
    #expect(!unexpected.provider.contains("api.groq.com"))
    await #expect(throws: InterviewError.invalidReview) { _ = try await unexpected.assess(request) }
    let audioOnly = try await typedReviewer(TypedInterviewFixture(output: #"{"pronunciation":"No basis"}"#))
    await #expect(throws: InterviewError.invalidReview) { _ = try await audioOnly.assess(request) }
}
