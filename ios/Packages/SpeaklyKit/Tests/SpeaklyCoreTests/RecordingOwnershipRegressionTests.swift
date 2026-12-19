import Foundation
import SpeaklyCore
@testable import SpeaklyServices
@testable import SpeaklyFeatures
import Testing

private actor RecordingRegressionStore: LessonRepository {
    private let lesson: Lesson
    private var position: Position?

    init() throws {
        let rows = (0..<8).map { index in
            [
                "id": "topic:topic-0:\(index)", "english": "Fixture sentence \(index + 1).",
                "ipa": "fɪkstʃər", "vietnamese": "Câu thử nghiệm \(index + 1).",
                "tipVI": "Đọc rõ từng từ.", "tipEN": "Speak clearly.", "audio": "audio/cafe/0-\(index).mp3",
            ]
        }
        lesson = try Lesson.decode(JSONSerialization.data(withJSONObject: [
            "id": "topic:topic-0", "titleVI": "Bài thử", "titleEN": "Fixture lesson", "level": "A2", "lines": rows,
        ] as [String: Any]))
    }

    func load() -> Lesson { lesson }
    func restore() -> Position? { position }
    func save(_ position: Position) { self.position = position }
}

/// Opaque distinct tokens at the PracticeModel/ReviewTakeSource boundary.
@MainActor
private final class RecordingRegressionAudio: ReviewTakeSource {
    var onInterruption: (@MainActor () -> Void)?
    var hasTake: Bool { last != nil }
    private let badAttempt: Int?
    private var number = 0
    private var active: Int?
    private var last: Data?
    private(set) var reads: [Data] = []
    private(set) var replays: [Data] = []

    init(badAttempt: Int? = nil) { self.badAttempt = badAttempt }

    func playSample(_ path: String) async throws {}

    func replay() async throws {
        guard let last else { throw PracticeError.unavailable }
        replays.append(last)
    }

    func begin() async throws {
        number += 1
        active = number
    }

    func finish() async throws {
        guard let active else { throw PracticeError.unavailable }
        self.active = nil
        if active == badAttempt { throw PracticeError.silent }
        last = Data([UInt8(active)])
    }

    func cancel() { active = nil }
    func clear() { active = nil; last = nil }

    func takeForApprovedReview() throws -> Data {
        guard let last else { throw PracticeError.unavailable }
        reads.append(last)
        return last
    }
}

private actor RecordingRegressionCloud: CloudReviewClient {
    struct Submission: Sendable, Equatable {
        let audio: Data
        let target: String
        let revision: UInt64
    }

    private let state: AIState
    private var submissions: [Submission] = []
    private var hold: Bool
    private var gate: CheckedContinuation<Void, Never>?

    init(holdFirst: Bool = false) {
        var configured = AIState()
        configured.enabled = true
        configured.primary = .groq
        configured.keyCounts = [.groq: 1] // No keys; only the approved-configuration shape.
        configured.revision = 4
        state = configured
        hold = holdFirst
    }

    func snapshot() -> AIState { state }
    func apply(_ change: AIChange, revision: UInt64) throws -> AIState { throw AIFailure(.permission) }
    func generate(system: String, user: String, revision: UInt64) throws -> AITextResult { throw AIFailure(.permission) }
    func listModels(revision: UInt64) throws -> [String] { throw AIFailure(.permission) }
    func probe(revision: UInt64) throws { throw AIFailure(.permission) }
    func cancel() {}

    func all() -> [Submission] { submissions }
    func isWaiting() -> Bool { gate != nil }

    func release() {
        hold = false
        gate?.resume()
        gate = nil
    }

    func reviewRecording(audio: Data, target: String, english: Bool, approval: CloudApproval,
                         update: @escaping @Sendable (CloudStage) -> Void) async throws -> CloudFeedback {
        guard approval.valid(in: state) else { throw AIFailure(.permission) }
        submissions.append(Submission(audio: audio, target: target, revision: approval.revision))
        if hold {
            await withCheckedContinuation { gate = $0 }
        }
        // Deliberately return even if the UI changed while this fabricated service was suspended.
        return try CloudFeedback(review: .groq(transcript: "Synthetic recognized words.",
                                               feedback: #"{"meaning":"Synthetic feedback."}"#))
    }
}

@MainActor
private func waitForMode(_ mode: PracticeModel.Mode, model: PracticeModel) async throws {
    let deadline = ContinuousClock.now.advanced(by: .seconds(6))
    while model.mode != mode && ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(model.mode == mode)
}

@MainActor
private func doRecording(_ model: PracticeModel) async throws {
    model.record()
    try await waitForMode(.recording, model: model)
    model.stop()
    try await waitForMode(.idle, model: model)
}

@MainActor
@Test func recordingConsentRejectsCanceledOrOldTakeAfterAFailedRetake() async throws {
    let audio = RecordingRegressionAudio(badAttempt: 2)
    let model = PracticeModel(store: try RecordingRegressionStore(), audio: audio)
    let client = RecordingRegressionCloud()
    let current = await client.snapshot()
    let request = RecordingRequestState()
    request.refresh(current)
    await model.load()
    let line = try #require(model.practice?.current)
    try await doRecording(model)
    let original = try #require(model.shareableTakeID)

    #expect(CloudApproval(state: current, confirmed: false) == nil)
    let before = await client.all()
    #expect(before.isEmpty && audio.reads.isEmpty)
    let grant = try #require(CloudApproval(state: current, confirmed: true))
    request.start(client: client, target: line.english, english: true, grant: grant, model: model, takeID: original)
    await request.waitForUpdates()
    #expect(request.result?.transcript == "Synthetic recognized words.")
    #expect(audio.reads == [Data([1])])

    // A failed second finish must not silently reuse the earlier audio for cloud review.
    model.record()
    #expect(model.shareableTakeID == nil)
    try await waitForMode(.recording, model: model)
    model.stop()
    try await waitForMode(.idle, model: model)
    #expect(model.problem == .silent)
    #expect(model.hasTake && model.shareableTakeID == nil)
    let recorded = model.recordedCount
    #expect(recorded == 1)
    request.stop(clearResult: true)
    request.start(client: client, target: line.english, english: true, grant: grant, model: model, takeID: original)
    await request.waitForUpdates()
    #expect(request.result == nil)
    #expect(audio.reads == [Data([1])])

    model.play(own: true)
    try await waitForMode(.idle, model: model)
    #expect(audio.replays == [Data([1])])
    #expect(model.shareableTakeID == nil)

    try await doRecording(model)
    let new = try #require(model.shareableTakeID)
    #expect(new != original)
    let stillOne = await client.all()
    #expect(stillOne.count == 1)
    request.start(client: client, target: line.english, english: true, grant: grant, model: model, takeID: original)
    await request.waitForUpdates()
    #expect(audio.reads == [Data([1])])
    let freshConfig = await client.snapshot()
    let anotherApproval = try #require(CloudApproval(state: freshConfig, confirmed: true))
    request.start(client: client, target: line.english, english: true, grant: anotherApproval, model: model, takeID: new)
    await request.waitForUpdates()
    let expectedTakes: [Data] = [Data([1]), Data([3])]
    #expect(audio.reads == expectedTakes)
    let submissions = await client.all()
    let submittedTargets = submissions.map(\.target)
    let submittedTakes = submissions.map(\.audio)
    let submittedRevisions = submissions.map(\.revision)
    #expect(submittedTargets == [line.english, line.english])
    #expect(submittedTakes == expectedTakes)
    #expect(submittedRevisions == [current.revision, current.revision])
}

@MainActor
@Test func recordingLateSuccessCannotAttachToANewSentenceEvenWithoutViewCancellation() async throws {
    let audio = RecordingRegressionAudio()
    let model = PracticeModel(store: try RecordingRegressionStore(), audio: audio)
    let client = RecordingRegressionCloud(holdFirst: true)
    // Release the synthetic provider even if an assertion or readiness check fails.
    defer { Task { await client.release() } }

    let request = RecordingRequestState()
    let snapshot = await client.snapshot()
    request.refresh(snapshot)
    let grant = try #require(CloudApproval(state: snapshot, confirmed: true))
    await model.load()
    let line = try #require(model.practice?.current)
    try await doRecording(model)
    let old = try #require(model.shareableTakeID)

    request.start(client: client, target: line.english, english: false, grant: grant, model: model, takeID: old)
    let deadline = ContinuousClock.now.advanced(by: .seconds(6))
    while !(await client.isWaiting()), ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    let entered = await client.isWaiting()
    try #require(entered)
    #expect(request.busy && request.result == nil)

    model.navigate(back: false)
    #expect(model.practice?.current.id != line.id)
    #expect(!model.hasTake && model.shareableTakeID == nil)
    // Exercise the stale-take guard independently of SwiftUI's onDisappear/cancellation.
    await client.release()
    await request.waitForUpdates()
    #expect(!request.busy && request.result == nil && request.failure == nil)
    #expect(audio.reads == [Data([1])])
    let captured = await client.all()
    #expect(captured.map(\.target) == [line.english])
}


@Test func exportedPCMFilesKeepExactSamplesAndRejectPartialQuietOrOverlongInput() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: dir) }
    func fixture(_ frames: Int, voiced: Bool) -> Data {
        var bytes = Data()
        func add<T: FixedWidthInteger>(_ n: T) {
            var value = n.littleEndian
            withUnsafeBytes(of: &value) { bytes.append(contentsOf: $0) }
        }
        bytes.append(contentsOf: "RIFF".utf8); add(UInt32(36 + frames * 2))
        bytes.append(contentsOf: "WAVEfmt ".utf8); add(UInt32(16)); add(UInt16(1)); add(UInt16(1))
        add(UInt32(8000)); add(UInt32(16000)); add(UInt16(2)); add(UInt16(16))
        bytes.append(contentsOf: "data".utf8); add(UInt32(frames * 2))
        for i in 0..<frames { add(Int16(voiced ? (i.isMultiple(of: 2) ? 12000 : -12000) : 0)) }
        return bytes
    }
    let url = dir.appendingPathComponent("take.wav")
    let original = fixture(8003, voiced: true) // not an exact 4096-frame block
    try original.write(to: url)
    #expect(try LocalPCMExport.read(url, size: original.count, window: .sentence) == original)
    let quiet = fixture(8003, voiced: false)
    try quiet.write(to: url)
    #expect(throws: PracticeError.silent) { try LocalPCMExport.read(url, size: quiet.count, window: .sentence) }
    let tooLong = fixture(45 * 8000 + 1, voiced: true)
    try tooLong.write(to: url)
    #expect(throws: PracticeError.content) { try LocalPCMExport.read(url, size: tooLong.count, window: .sentence) }
    #expect(try LocalPCMExport.read(url, size: tooLong.count, window: .longAnswer) == tooLong)
    try Data(original.dropLast(2)).write(to: url)
    #expect(throws: PracticeError.content) { try LocalPCMExport.read(url, size: original.count, window: .sentence) }
    try (original + Data([0, 0])).write(to: url)
    #expect(throws: PracticeError.content) { try LocalPCMExport.read(url, size: original.count, window: .sentence) }
}
