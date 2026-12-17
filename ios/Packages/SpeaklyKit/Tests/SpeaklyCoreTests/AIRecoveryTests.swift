import Foundation
import SpeaklyCore
import Testing

// Deterministic clock for service tests, no real waits. All access to the
// single mutable value takes the lock; the clock has no escaping callbacks.
final class AIClockFixture: AITime, @unchecked Sendable {
    private let lock = NSLock()
    private var elapsed = 0
    var milliseconds: Int { lock.withLock { elapsed } }
    func monotonicSeconds() -> TimeInterval { Double(milliseconds) / 1_000 }
    func now() -> Date { Date(timeIntervalSince1970: 1_700_000_000 + monotonicSeconds()) }
    func sleep(milliseconds: Int) async throws {
        try Task.checkCancellation()
        lock.withLock { elapsed += milliseconds }
    }
}

private actor ReviewAttempts {
    private var calls = [RecordingTurn]()
    private var valid = true
    func revoke() { valid = false }
    func guardPermission() throws { if !valid { throw AIFailure(.permission) } }
    func add(_ attempt: RecordingTurn) { calls.append(attempt) }
    func recorded() -> [RecordingTurn] { calls }
}

@Test func recordingStopsAfterFourTurnsAndResumesWithTextOnly() async throws {
    let clock = AIClockFixture()
    let events = ReviewAttempts()
    let result = try await AIRecordingRetry.run(recordingConsent: true, clock: clock, validate: {}) { turn in
        await events.add(turn)
        if turn.step == .transcribe { return "Hello." }
        if turn.number == 1 { throw AIFailure(.quota, status: 429, retrySeconds: 12) }
        if turn.number < 4 { throw AIFailure(.unavailable, status: 503, retrySeconds: 2) }
        return "Practice slowly."
    }
    let turns = await events.recorded()
    #expect(turns.map(\.provider) == [.gemini, .gemini, .groq, .groq, .gemini])
    #expect(turns.map(\.number) == [1, 1, 2, 3, 4])
    #expect(turns[1].step == .feedback(transcript: "Hello.", attachAudio: true))
    #expect(turns.suffix(3).allSatisfy { $0.step == .feedback(transcript: "Hello.", attachAudio: false) })
    #expect(clock.milliseconds == 12_000)
    #expect(result.textOnly && result.transcript == "Hello.")
}

@Test func recordingTimesOutWithoutFifthTurn() async throws {
    let clock = AIClockFixture()
    let events = ReviewAttempts()
    do {
        _ = try await AIRecordingRetry.run(recordingConsent: true, clock: clock, validate: {}) { turn in
            await events.add(turn)
            throw AIFailure(.timeout)
        }
        Issue.record("Should have stopped")
    } catch let error as AIFailure {
        #expect(error.kind == .timeout)
    }
    let turns = await events.recorded()
    #expect(turns.map(\.provider) == [.gemini, .groq, .groq, .gemini])
    #expect(clock.milliseconds == 5_000)
}

@Test func noConsentOrInvalidAudioStopsAtFirstProvider() async throws {
    for (permission, kind) in [(false, AIFailure.Kind.timeout), (true, .audio), (true, .key),
                               (true, .schema), (true, .billing), (true, .permission), (true, .model)] {
        let events = ReviewAttempts()
        do {
            _ = try await AIRecordingRetry.run(recordingConsent: permission, clock: AIClockFixture(),
                                               validate: {}) { turn in
                await events.add(turn)
                throw AIFailure(kind, status: 503)
            }
            Issue.record("Should have stopped")
        } catch let error as AIFailure {
            #expect(error.kind == kind)
        }
        let steps = await events.recorded()
        #expect(steps.map(\.provider) == [.gemini])
    }
}

@Test func recordingDoesNotScheduleLargeRetryOrShareAfterRevocation() async throws {
    let clock = AIClockFixture()
    let events = ReviewAttempts()
    do {
        _ = try await AIRecordingRetry.run(recordingConsent: true, clock: clock, validate: {}) { turn in
            await events.add(turn)
            throw AIFailure(.quota, status: 429, retrySeconds: 121)
        }
        Issue.record("Should have stopped")
    } catch let error as AIFailure {
        #expect(error.retrySeconds == 121)
    }
    let first = await events.recorded()
    #expect(first.map(\.provider) == [.gemini]) // The delay exceeds the entire review; no Groq disclosure.
    #expect(clock.milliseconds == 0)
    let cancel = ReviewAttempts()
    do {
        _ = try await AIRecordingRetry.run(recordingConsent: true, clock: clock, validate: {
            try await cancel.guardPermission()
        }) { step in
            await cancel.add(step)
            await cancel.revoke()
            return "Late transcript"
        }
        Issue.record("Should have stopped")
    } catch let error as AIFailure {
        #expect(error.kind == .permission)
    }
    let revoked = await cancel.recorded()
    #expect(revoked.count == 1)
}

@Test func recordingRetryHonorsLongerGroqDelay() async throws {
    let clock = AIClockFixture()
    let result = try await AIRecordingRetry.run(recordingConsent: true, clock: clock, validate: {}) { turn in
        if turn.number == 1 { throw AIFailure(.region, status: 400) }
        if turn.number == 2 { throw AIFailure(.quota, status: 429, retrySeconds: 18) }
        return turn.step == .transcribe ? "Hello" : "Good work."
    }
    #expect(clock.milliseconds == 18_000)
    #expect(result.provider == .groq && result.textOnly)
}

@Test func recordingWillNotStartAWaitOrAnotherProviderBeyondTheSharedBudget() async throws {
    let clock = AIClockFixture()
    let events = ReviewAttempts()
    do {
        _ = try await AIRecordingRetry.run(recordingConsent: true, clock: clock, validate: {}) { turn in
            await events.add(turn)
            try await clock.sleep(milliseconds: 45_000)
            if turn.number == 1 { throw AIFailure(.timeout) }
            throw AIFailure(.quota, status: 429, retrySeconds: 31)
        }
        Issue.record("The 31s wait does not fit into the 30s remaining")
    } catch let error as AIFailure {
        #expect(error.retrySeconds == 31)
    }
    let requests = await events.recorded()
    #expect(requests.map(\.provider) == [.gemini, .groq])
    #expect(clock.milliseconds == 90_000)
}

@Test func recordingBudgetIncludesPreparationAndCheckingResults() async throws {
    let clock = AIClockFixture()
    let budget = AIRecordingBudget(clock: clock)
    try await clock.sleep(milliseconds: 5_000)
    let events = ReviewAttempts()
    await #expect(throws: AIFailure(.timeout)) {
        _ = try await AIRecordingRetry.run(recordingConsent: true, clock: clock,
                                             budget: budget, validate: {}) { turn in
            await events.add(turn)
            try await clock.sleep(milliseconds: 115_000)
            return "Late transcript"
        }
    }
    let turns = await events.recorded()
    #expect(turns.count == 1 && turns.first?.step == .transcribe)
}
