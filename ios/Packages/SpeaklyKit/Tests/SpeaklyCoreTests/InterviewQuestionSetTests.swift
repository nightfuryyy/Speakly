import Foundation
@testable import SpeaklyCore
import Testing

private actor SetFixture: AIClient {
    let output: String
    let returned: AIVendor
    let invalidateAfter: Bool
    var calls = [String]()
    var state: AIState
    init(output: String, returned: AIVendor = .gemini, fallback: Bool = false, invalidateAfter: Bool = false) {
        var state = AIState()
        state.enabled = true; state.primary = .gemini; state.keyCounts = [.gemini: 1, .groq: 1]
        state.textFallback = fallback
        self.state = state; self.output = output; self.returned = returned; self.invalidateAfter = invalidateAfter
    }
    func snapshot() -> AIState { state }
    func apply(_ change: AIChange, revision: UInt64) throws -> AIState { throw InterviewError.unavailable }
    func listModels(revision: UInt64) throws -> [String] { throw InterviewError.unavailable }
    func probe(revision: UInt64) throws { throw InterviewError.unavailable }
    func speak(text: String, revision: UInt64) throws { throw InterviewError.unavailable }
    func cancel() { state.revision += 1; state.enabled = false }
    func generate(system: String, user: String, revision: UInt64) throws -> AITextResult {
        try Task.checkCancellation()
        guard system.contains("interview questions"), revision == state.revision, state.textReady else {
            throw InterviewError.unavailable
        }
        calls.append(user)
        if invalidateAfter { cancel() }
        return AITextResult(text: output, provider: returned, model: state.model(for: returned))
    }
}

private func setOutput(_ names: [String]) throws -> String {
    let rows = names.map { ["en": $0, "vi": "Bản dịch", "tip": "Nêu một ví dụ."] }
    return String(decoding: try JSONEncoder().encode(["questions": rows]), as: UTF8.self)
}
private func confirmedRequest(_ count: Int) throws -> InterviewQuestionRequest {
    var c = InterviewQuestionCriteria()
    c.role = "  Release engineer  "; c.focus = "Handoffs & review"
    return try #require(InterviewQuestionRequest(count: count, typed: c))
}
private func setGenerator(_ mock: SetFixture) async throws -> InterviewQuestionGenerator {
    let state = await mock.snapshot()
    return try #require(InterviewQuestionGenerator(client: mock, settings: state, english: true))
}

@Test func interviewSetSendsOnlyTypedFieldsAndRunsAllThreeOrSixQuestions() async throws {
    for n in [3, 6] {
        let questions = (1...n).map { "How did you handle step \($0)?" }
        let mock = try SetFixture(output: setOutput(questions))
        let service = try await setGenerator(mock), intent = try confirmedRequest(n)
        #expect(await mock.calls.isEmpty) // Opening setup/preview only reads the route.
        let data = try await service.generate(intent)
        let calls = await mock.calls
        try #require(calls.count == 1)
        let sent = try #require(try JSONSerialization.jsonObject(with: Data(calls[0].utf8)) as? [String: Any])
        #expect(Set(sent.keys) == ["count", "targetRole", "focus"])
        #expect(sent["count"] as? Int == n && sent["targetRole"] as? String == intent.criteria.role)
        #expect(sent["focus"] as? String == intent.criteria.focus)
        var saved = InterviewProfile()
        saved.title = "Private title"; saved.job = "Private employer"; saved.remember = true; saved.size = n
        var run = try InterviewRun(profile: saved, generated: data)
        for q in questions {
            #expect(run.question?.en == q && run.question?.example == nil)
            try run.advance(answer: "I coordinated it.", recorded: false)
        }
        #expect(run.isGenerated && run.question == nil && run.answered == n)
        #expect(!run.shareableNotes(english: true).contains("Private"))
    }
}

@Test func interviewSetRejectsEmptyHiddenAndOversizeCriteriaWithoutImplicitProfile() throws {
    for count in [0, 2, 9] {
        var c = InterviewQuestionCriteria(); c.role = "Support"
        #expect(InterviewQuestionRequest(count: count, typed: c) == nil)
    }
    for bad in ["", "   ", "\u{200B}", "role\u{202E}hidden", String(repeating: "a", count: 91)] {
        var c = InterviewQuestionCriteria(); c.role = bad
        #expect(InterviewQuestionRequest(count: 3, typed: c) == nil)
    }
    let text = String(repeating: "🌿", count: 46)
    var c = InterviewQuestionCriteria(); c.role = text
    #expect(InterviewQuestionRequest(count: 6, typed: c) == nil)
}

@Test func interviewSetRequiresVisibleCriteriaButPreservesVietnameseCombiningMarks() throws {
    for hidden in ["\u{0301}", "\u{0323}\u{0302}", "\u{034F}", "\u{FE0F}", "\u{115F}",
                   " \t\u{0301}\u{FE0F}\n"] {
        var input = InterviewQuestionCriteria()
        input.role = hidden
        #expect(InterviewQuestionRequest(count: 3, typed: input) == nil)
        input.focus = "Practise a handoff"
        #expect(InterviewQuestionRequest(count: 3, typed: input) == nil)
    }
    let role = "Ky\u{0303} su\u{031B} pha\u{0302}n ti\u{0301}ch"
    var valid = InterviewQuestionCriteria()
    valid.role = "  " + role + "  "
    valid.focus = "Phân tích yêu cầu\nBàn giao công việc"
    let accepted = try #require(InterviewQuestionRequest(count: 6, typed: valid))
    #expect(accepted.criteria.role.utf8.elementsEqual(role.utf8))
    #expect(accepted.criteria.focus == valid.focus)
    #expect(accepted.criteria.description.isEmpty)
}

@Test func interviewSetRejectsExpiredApprovalUnexpectedProviderAndInvalidSets() async throws {
    let ok = try setOutput(["First?", "Next?", "Last?"]), intent = try confirmedRequest(3)
    let offline = SetFixture(output: ok), stale = try await setGenerator(offline)
    await offline.cancel()
    await #expect(throws: InterviewError.unavailable) { _ = try await stale.generate(intent) }
    #expect(await offline.calls.isEmpty)
    let noSettings = await offline.snapshot()
    #expect(InterviewQuestionGenerator(client: offline, settings: noSettings, english: false) == nil)
    let mid = SetFixture(output: ok, invalidateAfter: true), changed = try await setGenerator(mid)
    await #expect(throws: InterviewError.unavailable) { _ = try await changed.generate(intent) }
    let cancelJob = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        return try await stale.generate(intent)
    }
    await #expect(throws: CancellationError.self) { _ = try await cancelJob.value }
    let unexpected = try await setGenerator(SetFixture(output: ok, returned: .groq))
    await #expect(throws: InterviewError.invalidQuestions) { _ = try await unexpected.generate(intent) }
    let backup = try await setGenerator(SetFixture(output: ok, returned: .groq, fallback: true))
    #expect(backup.provider.contains("api.groq.com"))
    _ = try await backup.generate(intent)
    for bad in [try setOutput(["Duplicate?", "duplicate?", "Third?"]), try setOutput(["Only one?"]),
                "not JSON", String(repeating: "x", count: 128 * 1_024 + 1)] {
        let generator = try await setGenerator(SetFixture(output: bad))
        await #expect(throws: InterviewError.invalidQuestions) { _ = try await generator.generate(intent) }
    }
}
