import Foundation
import SpeaklyCore
import Testing
@testable import SpeaklyFeatures

@MainActor
private final class PronunciationFakeAudio: PronunciationAudio, PracticeAudio {
    var recorder: any PracticeAudio { self }
    var onInterruption: (@MainActor () -> Void)?
    var hasTake = false
    var events = [String]()
    var windows = [RecordingWindow]()
    var paces = [SamplePace]()
    var refusal: PracticeError?
    func play(_ sample: PronunciationSample, slow: Bool) async throws {
        if let refusal { throw refusal }
        events.append("sample")
    }
    func play(_ sample: PronunciationSample, pace: SamplePace) async throws {
        paces.append(pace)
        try await play(sample, slow: false)
    }
    func begin() async throws {
        if let refusal { throw refusal }
        events.append("begin")
    }
    func begin(window: RecordingWindow) async throws {
        windows.append(window)
        try await begin()
    }
    func finish() async throws {
        if let refusal { throw refusal }
        hasTake = true
        events.append("end")
    }
    func replay() async throws { events.append("replay") }
    func cancel() {}
    func clear() { hasTake = false }
    func stop() {}
    func playSample(_ path: String) async throws {}
}

@MainActor
private final class PronunciationFakeShadow: AdvancedShadow {
    func prepare(_ text: String) async {}

    var available = true
    var playing: String?
    var attempts = 0

    func start(_ text: String) -> Bool {
        attempts += 1
        guard available else { return false }
        playing = text
        return true
    }

    func stop() { playing = nil }
}

@MainActor
private func awaitPronunciation(_ player: PronunciationPlayback, _ target: PronunciationPlayback.State) async throws {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: .seconds(3))
    while player.state != target && clock.now < deadline { try await Task.sleep(for: .milliseconds(10)) }
    try #require(player.state == target)
}

@MainActor @Test func voiceFailuresAndCancellationNeverUnlockAnswers() async throws {
    let fake = PronunciationFakeAudio()
    let player = PronunciationPlayback(fake)
    let sample = PronunciationSample(text: "ship")
    var unlocked = false
    fake.refusal = .unavailable
    player.play(sample, at: .quiz) { unlocked = true }
    try await awaitPronunciation(player, .idle)
    #expect(player.error == .unavailable)
    #expect(player.location == .quiz)
    let stamp = player.errorStamp
    #expect(stamp == 1)
    #expect(!unlocked)
    fake.refusal = nil
    player.play(sample) { unlocked = true }
    player.cancel(clear: true)
    await Task.yield()
    #expect(!unlocked)
    player.play(sample, pace: .brisk, at: .example) { unlocked = true }
    try await awaitPronunciation(player, .idle)
    #expect(unlocked)
    #expect(player.errorStamp == stamp)
    #expect(fake.paces == [.brisk])
    #expect(player.location == .example)
    #expect(fake.events == ["sample"])
}

@MainActor @Test func mediaProgressCountsFirstValidManualOrTimedTakeOnly() async throws {
    for timed in [false, true] {
        let fake = PronunciationFakeAudio()
        var count = 0
        let player = PronunciationPlayback(fake) { count += 1 }
        player.record(seconds: 6)
        try await awaitPronunciation(player, .recording)
        player.cancel()
        player.record(seconds: 6)
        try await awaitPronunciation(player, .recording)
        fake.refusal = .unavailable
        player.finish()
        try await awaitPronunciation(player, .idle)
        #expect(count == 0)
        fake.refusal = nil
        player.record(seconds: timed ? 1 : 6)
        try await awaitPronunciation(player, .recording)
        if !timed { player.finish() }
        try await awaitPronunciation(player, .idle)
        #expect(count == 1)
        player.record(seconds: 6)
        try await awaitPronunciation(player, .recording)
        player.finish()
        try await awaitPronunciation(player, .idle)
        #expect(count == 1)
    }
}

@MainActor @Test func pronunciationRecordingIsOptInBoundedAndClearedOnChange() async throws {
    let fake = PronunciationFakeAudio()
    let player = PronunciationPlayback(fake)
    fake.refusal = .microphoneDenied
    player.record(seconds: 6)
    try await awaitPronunciation(player, .idle)
    #expect(player.error == .microphoneDenied)
    #expect(!player.hasTake)
    fake.refusal = nil
    player.record(seconds: 6)
    try await awaitPronunciation(player, .recording)
    player.play(PronunciationSample(text: "must not play"))
    player.finish()
    try await awaitPronunciation(player, .idle)
    #expect(player.hasTake)
    player.play(PronunciationSample(text: "ship"), thenTake: true)
    try await awaitPronunciation(player, .idle)
    #expect(fake.events == ["begin", "end", "sample", "replay"])
    player.record(seconds: 6)
    try await awaitPronunciation(player, .recording)
    fake.onInterruption?()
    #expect(player.error == .interrupted)
    #expect(player.hasTake)
    player.cancel(clear: true)
    #expect(!player.hasTake)
    #expect(!fake.hasTake)
    try await checkShadowingFollowsTheRecordingLifecycle()
}

@MainActor @Test func leavingAPronunciationScreenKeepsTheTake() async throws {
    let fake = PronunciationFakeAudio()
    let player = PronunciationPlayback(fake)
    player.suspend()
    #expect(player.state == .idle && player.error == nil)

    player.record(seconds: 6)
    try await awaitPronunciation(player, .recording)
    player.suspend()
    #expect(player.state == .saving)
    player.suspend() // The tab and the app can both go away; the second call must not drop the take.
    #expect(player.state == .saving)
    try await awaitPronunciation(player, .idle)
    #expect(player.hasTake)
    #expect(player.error == nil)

    player.replay()
    #expect(player.state == .playback)
    player.suspend()
    #expect(player.state == .idle)
    #expect(player.hasTake && player.error == nil)

    let closing = PronunciationFakeAudio()
    var sheet: PronunciationPlayback? = PronunciationPlayback(closing)
    sheet?.record(seconds: 6)
    try await awaitPronunciation(try #require(sheet), .recording)
    sheet?.suspend()
    sheet = nil
    for _ in 0..<200 where !closing.hasTake { try await Task.sleep(for: .milliseconds(5)) }
    #expect(closing.hasTake, "A closed screen still finishes the take and releases the microphone")
}

@MainActor @Test func retellRecorderStartsOnlyAfterPermissionAndStopsBeforeReplay() async throws {
    let fake = PronunciationFakeAudio()
    let player = PronunciationPlayback(fake)
    let round = AdvancedRetell()
    var clockStarts = 0
    fake.refusal = .microphoneDenied
    player.record(seconds: round.seconds, window: round.recordingWindow) { clockStarts += 1 }
    try await awaitPronunciation(player, .idle)
    #expect(player.error == .microphoneDenied)
    #expect(clockStarts == 0 && !player.hasTake)

    fake.refusal = nil
    player.record(seconds: round.seconds, window: round.recordingWindow) { clockStarts += 1 }
    try await awaitPronunciation(player, .recording)
    #expect(fake.windows == [.retellFour, .retellFour])
    #expect(clockStarts == 1)
    player.finish()
    #expect(player.state == .saving)
    try await awaitPronunciation(player, .idle)
    #expect(player.hasTake)
    player.replay()
    #expect(player.state == .playback)
    try await awaitPronunciation(player, .idle)
    #expect(fake.events == ["begin", "end", "replay"])
}

@MainActor private func checkShadowingFollowsTheRecordingLifecycle() async throws {
    let audio = PronunciationFakeAudio()
    let player = PronunciationPlayback(audio)
    let shadow = PronunciationFakeShadow()
    let model = "Hear this model while recording."

    audio.refusal = .microphoneDenied
    player.record(seconds: 6, shadow: (shadow, model))
    try await awaitPronunciation(player, .idle)
    #expect(shadow.attempts == 0)

    audio.refusal = nil
    player.record(seconds: 6, shadow: (shadow, model))
    try await awaitPronunciation(player, .recording)
    #expect(shadow.playing == model)
    player.finish()
    #expect(shadow.playing == nil)
    try await awaitPronunciation(player, .idle)
    #expect(player.hasTake)

    player.record(seconds: 6, shadow: (shadow, model))
    try await awaitPronunciation(player, .recording)
    audio.onInterruption?()
    #expect(shadow.playing == nil)
    #expect(player.error == .interrupted)
    // A call or an unplugged headset ends the take but keeps what was already said.
    try await awaitPronunciation(player, .idle)
    #expect(player.hasTake && player.error == .interrupted)

    shadow.available = false
    player.record(seconds: 6, shadow: (shadow, model))
    try await awaitPronunciation(player, .idle)
    #expect(player.missingShadowVoice)
    #expect(audio.events == ["begin", "end", "begin", "end", "begin"])
}
