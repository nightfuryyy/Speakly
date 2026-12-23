import CaptureBuffer
import Foundation
import SpeaklyCore
@testable import SpeaklyFeatures
import SpeaklyServices
import Testing

private var contentRoot: URL {
    let test = URL(fileURLWithPath: #filePath)
    return (0..<5).reduce(test) { url, _ in url.deletingLastPathComponent() }
        .appendingPathComponent("Generated/Lesson")
}

private func lesson() throws -> Lesson {
    try Lesson.decode(Data(contentsOf: contentRoot.appendingPathComponent("lesson.json")))
}

@Test func exportedContractRoundTrip() throws {
    var practice = Practice(lesson: try lesson())
    #expect(practice.lesson.id == "topic:topic-0")
    #expect(practice.lesson.lines.count == 8)
    #expect(practice.current.english == "Could I get an iced latte, please?")
    #expect(practice.step == .listen)
    practice.heardSample()
    #expect(practice.step == .speak)
    practice.recorded()
    #expect(practice.step == .replay)
    let saved = try JSONEncoder().encode(practice.position)
    let position = try JSONDecoder().decode(Position.self, from: saved)
    #expect(position == practice.position)
    let keys = try #require(JSONSerialization.jsonObject(with: saved) as? [String: Any])
    #expect(Set(keys.keys) == Set(["version", "lessonID", "lineID", "step"]))
    let cold = Practice(lesson: practice.lesson, saved: position)
    #expect(cold.step == .speak)
    practice.replayed()
    #expect(practice.step == .compare)
    #expect(Practice(lesson: practice.lesson, saved: practice.position).step == .speak)
    practice.heardSample()
    #expect(practice.step == .compare)
}

@Test func movesByIDAndRecoversWithoutMigratingUnknownIDs() throws {
    let topic = try lesson()
    var practice = Practice(lesson: topic)
    practice.next()
    practice.next()
    #expect(Practice(lesson: topic, saved: practice.position).index == 2)
    practice.previous()
    #expect(practice.index == 1)
    for _ in 0..<7 { practice.next() }
    #expect(practice.step == .complete)
    practice.next()
    #expect(practice.index == 0 && practice.step == .listen)
    let missing = Position(lessonID: topic.id, lineID: "missing", step: .compare)
    #expect(Practice(lesson: topic, saved: missing).step == .listen)
}

@Test func boundedMonoInputHonorsStrideAndCapacity() throws {
    let buffer = try #require(sp_allocate(3))
    defer { sp_release(buffer) }
    let data: [Float] = [0.25, 0, 0.5, 0, 0.75, 0, 1, 0]
    data.withUnsafeBufferPointer { sp_push(buffer, $0.baseAddress, 4, 2) }
    #expect(sp_count(buffer) == 3)
    #expect(sp_is_full(buffer) == 1)
    let samples = try #require(sp_samples(buffer))
    #expect(samples[0] == 0.25 && samples[2] == 0.75)
    #expect(sp_allocate(0) == nil)
}

@Test func savedCursorSurvivesNewRepository() async throws {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: temp) }
    let repo = LocalStore(content: contentRoot, directory: temp)
    let start = try await repo.restore()
    #expect(start == nil)
    var practice = Practice(lesson: try await repo.load())
    practice.next()
    practice.heardSample()
    try await repo.save(practice.position)
    let reopened = LocalStore(content: contentRoot, directory: temp)
    let saved = try await reopened.restore()
    #expect(saved == practice.position)
}

private actor MemoryLesson: LessonRepository {
    let topic: Lesson
    init(_ topic: Lesson) { self.topic = topic }
    func load() -> Lesson { topic }
    func restore() -> Position? { nil }
    func save(_ position: Position) {}
}

@MainActor
private final class FakeAudio: ReviewTakeSource, LocalTakeFiles {
    var validImport = true
    func importTake(from url: URL, window: RecordingWindow) async throws {
        guard validImport && !window.isRetell else { throw PracticeError.content }
        hasTake = true
    }
    func exportLocalTake() throws -> Data {
        guard hasTake else { throw PracticeError.unavailable }
        return Data([42])
    }
    var approvedTake = Data()
    func takeForApprovedReview() throws -> Data { approvedTake }
    var onInterruption: (@MainActor () -> Void)?
    var hasTake = false
    var reachedLimit = false
    var deny = false
    var failFinish = false
    var samplePace: SamplePace?
    var startedWindow: RecordingWindow?
    var transcriptCalls = 0
    var delayed = false
    var speechIssue: LocalTranscriptError?
    var fixtureTranscript = "A small coffee."
    var permissionModes = [Bool]()
    var delayUntilReleased = false
    var releaseASR: CheckedContinuation<String, any Error>?
    func localTranscript(requestPermission: Bool) async throws -> String {
        permissionModes.append(requestPermission)
        return try await localTranscript()
    }
    func localTranscript() async throws -> String {
        transcriptCalls += 1
        if delayed { try await Task.sleep(for: .milliseconds(120)) }
        if let speechIssue { throw speechIssue }
        if delayUntilReleased {
            return try await withCheckedThrowingContinuation { releaseASR = $0 }
        }
        return fixtureTranscript
    }

    func playSample(_ path: String) async throws {}
    func playSample(_ path: String, pace: SamplePace) async throws { samplePace = pace }
    func replay() async throws {}
    func begin() async throws { if deny { throw PracticeError.microphoneDenied } }
    func begin(window: RecordingWindow) async throws {
        try await begin()
        startedWindow = window
    }
    func finish() async throws {
        if failFinish { throw PracticeError.silent }
        hasTake = true
    }
    func cancel() {}
    func clear() { hasTake = false }
}

@MainActor
private func settle(_ model: PracticeModel, _ expected: PracticeModel.Mode) async throws {
    for _ in 0..<200 {
        if model.mode == expected { return }
        try await Task.sleep(for: .milliseconds(5))
    }
    throw PracticeError.unavailable
}

@MainActor
@Test func firstTakeCutShortByACallIsKeptAndLeavingOnPurposeStillDiscards() async throws {
    let audio = FakeAudio()
    let model = PracticeModel(store: MemoryLesson(try lesson()), audio: audio, window: .longAnswer)
    await model.load()
    model.record()
    try await settle(model, .recording)
    audio.onInterruption?()
    try await settle(model, .idle)
    #expect(model.hasTake && model.keptInterruptedTake && model.recordedCount == 1)
    model.play(own: true)
    #expect(model.problem == nil && !model.keptInterruptedTake)
    try await settle(model, .idle)

    let other = PracticeModel(store: MemoryLesson(try lesson()), audio: FakeAudio(), window: .longAnswer)
    await other.load()
    other.record()
    try await settle(other, .recording)
    other.interrupt()
    #expect(other.mode == .idle && !other.hasTake && other.recordedCount == 0)
}

@MainActor
@Test func previousTakeSurvivesInterruptionAndQuietRetry() async throws {
    let audio = FakeAudio()
    let model = PracticeModel(store: MemoryLesson(try lesson()), audio: audio)
    await model.load()
    model.record()
    try await settle(model, .recording)
    model.stop()
    try await settle(model, .idle)
    #expect(model.hasTake)
    #expect(model.shareableTakeID != nil)
    model.record()
    #expect(model.shareableTakeID == nil)
    try await settle(model, .recording)
    audio.onInterruption?()
    try await settle(model, .idle)
    #expect(model.shareableTakeID != nil, "Words spoken before a call are kept")
    #expect(model.problem == .interrupted && model.keptInterruptedTake)
    #expect(model.hasTake)
    audio.failFinish = true
    model.record()
    #expect(!model.keptInterruptedTake)
    try await settle(model, .recording)
    audio.onInterruption?()
    audio.onInterruption?()  // iOS may report one call twice.
    try await settle(model, .idle)
    #expect(model.problem == .interrupted && !model.keptInterruptedTake, "Nothing was said before this call")
    #expect(model.shareableTakeID == nil && model.hasTake)
    model.record()
    try await settle(model, .recording)
    model.stop()
    try await settle(model, .idle)
    #expect(model.problem == .silent)
    #expect(model.hasTake)
    #expect(model.shareableTakeID == nil)
    audio.failFinish = false
    model.record()
    try await settle(model, .recording)
    model.stop()
    try await settle(model, .idle)
    #expect(model.recordedCount == 3 && model.completedTurnCount == 1)
    let approvedID = try #require(model.shareableTakeID)
    model.play(own: true)
    try await settle(model, .idle)
    #expect(model.shareableTakeID == approvedID)
    model.navigate(back: false)
    #expect(model.shareableTakeID == nil)
    #expect(!model.hasTake)
    audio.deny = true
    model.record()
    try await settle(model, .idle)
    #expect(model.problem == .microphoneDenied)
    model.play(own: false)
    try await settle(model, .idle)
    #expect(model.practice?.step == .speak)
}
@MainActor
@Test func leavingTheScreenKeepsTheTakeAndPressingStopIsNotAnError() async throws {
    let audio = FakeAudio()
    let model = PracticeModel(store: MemoryLesson(try lesson()), audio: audio)
    await model.load()
    model.play(own: false)
    model.stopPlayback()
    #expect(model.mode == .idle)
    #expect(model.problem == nil, "The learner asked for silence")
    #expect(model.practice?.step == .listen, "A stopped sample was not heard to the end")

    model.record()
    try await settle(model, .recording)
    model.stopPlayback()
    #expect(model.mode == .recording, "Stop playback never ends a recording")
    model.suspend()
    try await settle(model, .idle)
    #expect(model.hasTake && model.shareableTakeID != nil)
    #expect(model.problem == nil && model.recordedCount == 1)

    model.play(own: true)
    model.suspend()
    #expect(model.mode == .idle && model.problem == nil && model.hasTake)

    model.record()
    model.suspend()
    #expect(model.mode == .idle && model.problem == nil, "Leaving during the permission prompt starts nothing")

    let closing = FakeAudio()
    var sheet: PracticeModel? = PracticeModel(store: MemoryLesson(try lesson()), audio: closing)
    await sheet?.load()
    sheet?.record()
    try await settle(try #require(sheet), .recording)
    sheet?.suspend()
    sheet = nil
    for _ in 0..<200 where !closing.hasTake { try await Task.sleep(for: .milliseconds(5)) }
    #expect(closing.hasTake, "A closed screen still finishes the take and releases the microphone")
}

@MainActor
@Test func fullBufferEndsTheAttemptAndDoesNotRestart() async throws {
    let audio = FakeAudio()
    audio.reachedLimit = true
    let model = PracticeModel(store: MemoryLesson(try lesson()), audio: audio)
    await model.load()
    model.record()
    try await settle(model, .idle)
    #expect(model.hasTake && model.stoppedAtLimit)
    #expect(model.practice?.step == .replay)
    model.navigate(back: false)
    #expect(!model.hasTake && !model.stoppedAtLimit)
}

@Test func corruptAndUnrelatedPositionNeverChangeTheLesson() async throws {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: temp) }
    let repo = LocalStore(content: contentRoot, directory: temp)
    let topic = try await repo.load()
    let foreign = Position(lessonID: "notThisLesson", lineID: topic.lines[2].id, step: .complete)
    try await repo.save(foreign)
    let saved = try await repo.restore()
    #expect(Practice(lesson: topic, saved: saved).index == 0)
    try Data("broken".utf8).write(to: temp.appendingPathComponent("speakly-position-v1.json"))
    await #expect(throws: DecodingError.self) { try await repo.restore() }
    try await repo.save(Practice(lesson: topic).position)
    let recovered = try await repo.restore()
    #expect(recovered?.lineID == topic.lines[0].id)
}

@MainActor
@Test func transcriptionRequiresAnExplicitActionAndNeverAttachesToTheNextSentence() async throws {
    let audio = FakeAudio()
    let model = PracticeModel(store: MemoryLesson(try lesson()), audio: audio)
    await model.load()
    do {
        _ = try await model.localTranscript()
        Issue.record("Empty take must not reach recognition")
    } catch let failure as LocalTranscriptError {
        #expect(failure == .noResult)
    }
    model.record()
    try await settle(model, .recording)
    model.stop()
    try await settle(model, .idle)
    #expect(model.hasTake)
    #expect(audio.transcriptCalls == 0)
    let draft = try await model.localTranscript()
    #expect(draft == "A small coffee.")
    audio.delayed = true
    let work = Task { try await model.localTranscript() }
    for _ in 0..<100 where audio.transcriptCalls < 2 { await Task.yield() }
    #expect(audio.transcriptCalls == 2)
    model.navigate(back: false)
    do {
        _ = try await work.value
        Issue.record("Late transcript reached a different sentence")
    } catch is CancellationError {}
    #expect(model.hasTake == false)
}

@Test func windowsBoundEverySupportedHardwareRate() throws {
    let short = try RecordingWindow.sentence.frameLimit(sampleRate: 48_000)
    let long = try RecordingWindow.longAnswer.frameLimit(sampleRate: 48_000)
    let largest = try RecordingWindow.longAnswer.frameLimit(sampleRate: 192_000)
    #expect(short == 2_160_000)
    #expect(long == 4_320_000)
    #expect(largest == 17_280_000)
    #expect(sp_allocate(largest + 1) == nil)
    for invalid in [Double.nan, Double.infinity, 7_999.0, 192_001.0] {
        #expect(throws: PracticeError.unavailable) {
            _ = try RecordingWindow.longAnswer.frameLimit(sampleRate: invalid)
        }
    }
}

@MainActor
@Test func selectedWindowReachesRecorderAndStopsAtCapacity() async throws {
    for window in RecordingWindow.allCases {
        let audio = FakeAudio()
        audio.reachedLimit = true
        let model = PracticeModel(store: MemoryLesson(try lesson()), audio: audio, window: window)
        await model.load()
        model.record()
        try await settle(model, .idle)
        #expect(model.hasTake)
        #expect(model.stoppedAtLimit)
        #expect(model.maxRecordingSeconds == window.rawValue)
        #expect(audio.startedWindow == window)
    }
}

@MainActor @Test func paceChangesOnlyTheReferenceNotTheTake() async throws {
    let audio = FakeAudio()
    let model = PracticeModel(store: MemoryLesson(try lesson()), audio: audio)
    await model.load()
    model.play(own: false, pace: .relaxed)
    try await settle(model, .idle)
    #expect(audio.samplePace == .relaxed)
    model.record()
    try await settle(model, .recording)
    model.stop()
    try await settle(model, .idle)
    model.play(own: true, pace: .brisk)
    try await settle(model, .idle)
    #expect(audio.samplePace == .relaxed)
    #expect(model.practice?.step == .compare)
}


@MainActor
func practiceFixtureForReview(_ audioBytes: Data) async throws -> PracticeModel {
    let audio = FakeAudio()
    audio.approvedTake = audioBytes
    let model = PracticeModel(store: MemoryLesson(try lesson()), audio: audio)
    await model.load()
    model.record()
    try await settle(model, .recording)
    model.stop()
    try await settle(model, .idle)
    return model
}

@MainActor private func awaitLocal(_ condition: () -> Bool) async throws {
    for _ in 0..<400 {
        if condition() { return }
        try await Task.sleep(for: .milliseconds(3))
    }
    throw PracticeError.unavailable
}

@MainActor private func recordForLocalFeedback(_ model: PracticeModel) async throws {
    model.record()
    try await settle(model, .recording)
    model.stop()
    try await settle(model, .idle)
}

@MainActor
@Test func localAnswerRemainsEditableAfterDenialSilenceAndReplay() async throws {
    let audio = FakeAudio()
    let model = PracticeModel(store: MemoryLesson(try lesson()), audio: audio, window: .longAnswer)
    await model.load()
    let feedback = model.localFeedback
    let reference = LocalFeedbackPrompt.reference("A small coffee")
    try await recordForLocalFeedback(model)
    feedback.transcribe(model, prompt: reference, automatically: true)
    #expect(audio.permissionModes.isEmpty && !feedback.reading)
    audio.speechIssue = .permission
    feedback.transcribe(model, prompt: reference)
    try await awaitLocal { !feedback.reading }
    #expect(feedback.notice == .permission && feedback.comparison == nil && model.hasTake)
    feedback.edit("A small coffee.")
    feedback.check(reference)
    feedback.edit("A small coffee.") // Commit on blur, no actual edit.
    #expect(feedback.comparison?.score == 100)
    model.play(own: true)
    try await settle(model, .idle)
    #expect(feedback.draft == "A small coffee." && feedback.comparison?.score == 100)
    feedback.edit("A hot coffee.")
    #expect(feedback.comparison == nil)
    feedback.check(reference)
    #expect(feedback.comparison?.score == 67)
    feedback.leave()
    #expect(model.localFeedback.draft == "A hot coffee." && !feedback.automatic)
    try await recordForLocalFeedback(model)
    #expect(feedback.draft.isEmpty && feedback.comparison == nil)
    audio.speechIssue = nil
    audio.fixtureTranscript = "   ..."
    feedback.transcribe(model, prompt: reference)
    try await awaitLocal { !feedback.reading }
    #expect(feedback.notice == .noWords && feedback.comparison == nil)
    audio.fixtureTranscript = "My own proposed answer."
    feedback.transcribe(model, prompt: .freeResponse)
    try await awaitLocal { !feedback.reading }
    #expect(feedback.draft == audio.fixtureTranscript && feedback.comparison == nil)
    feedback.edit("A different valid answer.")
    feedback.check(.freeResponse)
    #expect(feedback.draft == "A different valid answer." && feedback.comparison == nil)
}

@MainActor
@Test func localAutoUsesPriorConsentAndIgnoresRetakesClosedViewsAndOldPlayers() async throws {
    let audio = FakeAudio()
    let model = PracticeModel(store: MemoryLesson(try lesson()), audio: audio)
    await model.load()
    let state = model.localFeedback
    let prompt = LocalFeedbackPrompt.reference("A small coffee.")
    try await recordForLocalFeedback(model)
    state.setAutomatic(true)
    #expect(!state.automatic && !state.canOfferAutomatic)
    state.transcribe(model, prompt: prompt)
    try await awaitLocal { !state.reading }
    #expect(state.comparison?.score == 100 && state.canOfferAutomatic)
    state.setAutomatic(true)
    try await recordForLocalFeedback(model)
    state.transcribe(model, prompt: prompt, automatically: true)
    try await awaitLocal { !state.reading }
    state.transcribe(model, prompt: prompt, automatically: true)
    #expect(audio.permissionModes == [true, false] && state.comparison?.score == 100)
    // Delay the service *after* the take is snapshotted; it deliberately ignores cancellation.
    audio.delayUntilReleased = true
    try await recordForLocalFeedback(model)
    state.transcribe(model, prompt: prompt, automatically: true)
    try await awaitLocal { audio.releaseASR != nil }
    let first = try #require(audio.releaseASR); audio.releaseASR = nil
    try await recordForLocalFeedback(model)
    audio.delayUntilReleased = false
    audio.fixtureTranscript = "The new take."
    state.transcribe(model, prompt: prompt, automatically: true)
    try await awaitLocal { !state.reading }
    first.resume(returning: "stale result from previous take")
    await Task.yield()
    #expect(state.draft == "The new take.")
    // A late result must not be published even if the same take remains playable.
    try await recordForLocalFeedback(model)
    audio.delayUntilReleased = true
    state.transcribe(model, prompt: prompt, automatically: true)
    try await awaitLocal { audio.releaseASR != nil }
    state.leave()
    audio.releaseASR?.resume(returning: "late result after close"); audio.releaseASR = nil
    await Task.yield()
    #expect(!state.automatic && state.draft.isEmpty && state.comparison == nil)
    audio.failFinish = true
    try await recordForLocalFeedback(model)
    #expect(model.hasTake && model.shareableTakeID == nil)
    let calledBefore = audio.transcriptCalls
    state.transcribe(model, prompt: prompt)
    #expect(!state.reading && audio.transcriptCalls == calledBefore && state.draft.isEmpty)
}

@MainActor
@Test func readAlongPreferenceOnlyChecksScriptedTakesOnceWithoutPermissionUI() async throws {
    let audio = FakeAudio()
    let model = PracticeModel(store: MemoryLesson(try lesson()), audio: audio)
    await model.load()
    let state = model.localFeedback
    let prompt = LocalFeedbackPrompt.reference("Could I get an iced latte, please?")
    try await recordForLocalFeedback(model)
    state.transcribe(model, prompt: .freeResponse, automatically: true, readAlongPreference: true)
    #expect(audio.permissionModes.isEmpty)
    audio.fixtureTranscript = "Could I get an ice latte please"
    state.transcribe(model, prompt: prompt, automatically: true, readAlongPreference: true)
    try await awaitLocal { !state.reading }
    #expect(!state.edited && state.comparison?.score == 86)
    state.edit("Could I get an iced latte please please")
    state.check(prompt)
    #expect(state.edited && state.comparison?.score == 88)
    let saved = state.draft
    state.edit(String(repeating: "ộ", count: 1_366))
    state.check(prompt)
    #expect(state.notice == .textLimit && state.draft == saved && state.comparison == nil)
    state.edit(saved)
    #expect(state.notice == nil)
    state.transcribe(model, prompt: prompt, automatically: true, readAlongPreference: true)
    #expect(audio.permissionModes == [false])
    state.resetPrompt()
    #expect(!state.edited && state.draft.isEmpty && state.comparison == nil)
    try await recordForLocalFeedback(model)
    audio.speechIssue = .permission
    state.transcribe(model, prompt: prompt, automatically: true, readAlongPreference: true)
    try await awaitLocal { !state.reading }
    #expect(audio.permissionModes == [false, false])
    #expect(state.notice == .permission && model.hasTake)
}

@MainActor
@Test func fileTakeUsesLocalPathKeepsLastGoodOnFailureAndCountsOnlyOnce() async throws {
    let audio = FakeAudio()
    var turns: [String] = []
    let model = PracticeModel(store: MemoryLesson(try lesson()), audio: audio, onCompletedTurn: { turns.append($0) })
    await model.load()
    let picked = URL(fileURLWithPath: "/synthetic/selected.wav")
    model.importLocalTake(picked)
    try await settle(model, .idle)
    let first = try #require(model.shareableTakeID)
    #expect(model.importedTake && model.hasTake && model.completedTurnCount == 1)
    #expect(try model.exportLocalTake() == Data([42]))
    audio.validImport = false
    model.importLocalTake(picked)
    try await settle(model, .idle)
    #expect(model.importFailed && model.shareableTakeID == first && model.completedTurnCount == 1)
    #expect(try await model.localTranscript() == audio.fixtureTranscript)
    model.record()
    try await settle(model, .recording)
    model.stop()
    try await settle(model, .idle)
    #expect(!model.importedTake && model.recordedCount == 2 && model.completedTurnCount == 1)
    let expected = try #require(model.practice?.current.id)
    #expect(turns == [expected] && model.onlineReviewEligible)
    let captured = model.shareableTakeID
    model.importLocalTake(picked)
    try await settle(model, .idle)
    #expect(model.shareableTakeID == captured && model.hasTake && !model.onlineReviewEligible)
    model.navigate(back: false)
    #expect(!model.hasTake && model.shareableTakeID == nil)
}

@MainActor @Test func completedLiveTurnCountsOnceWithoutExposingLocalAudio() async throws {
    var turns = [String]()
    let model = PracticeModel(store: MemoryLesson(try lesson()), audio: FakeAudio(), onCompletedTurn: { turns.append($0) })
    await model.load()
    model.completeSpeechTurn()
    model.completeSpeechTurn()
    #expect(turns.count == 1 && model.completedTurnCount == 1)
    #expect(!model.hasTake && model.shareableTakeID == nil && !model.onlineReviewEligible)
    model.record()
    try await settle(model, .recording)
    model.stop()
    try await settle(model, .idle)
    #expect(model.hasTake && turns.count == 1)
}
