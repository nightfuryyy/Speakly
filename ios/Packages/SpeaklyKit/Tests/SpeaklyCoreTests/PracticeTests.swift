import CaptureBuffer
import Foundation
import SpeaklyCore
import SpeaklyFeatures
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
private final class FakeAudio: ReviewTakeSource {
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
    func localTranscript() async throws -> String {
        transcriptCalls += 1
        if delayed { try await Task.sleep(for: .milliseconds(120)) }
        return "A small coffee."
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
    #expect(model.shareableTakeID == nil)
    #expect(model.problem == .interrupted)
    #expect(model.hasTake)
    audio.failFinish = true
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
