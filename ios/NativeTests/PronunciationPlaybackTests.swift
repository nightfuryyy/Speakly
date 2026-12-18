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
    var refusal: PracticeError?
    func play(_ sample: PronunciationSample, slow: Bool) async throws {
        if let refusal { throw refusal }
        events.append("sample")
    }
    func begin() async throws {
        if let refusal { throw refusal }
        events.append("begin")
    }
    func finish() async throws { hasTake = true; events.append("end") }
    func replay() async throws { events.append("replay") }
    func cancel() {}
    func clear() { hasTake = false }
    func stop() {}
    func playSample(_ path: String) async throws {}
}

@MainActor
private final class ShadowFake: AdvancedShadow {
    var text: String?
    var available = true
    func start(_ text: String) -> Bool {
        if available { self.text = text }
        return available
    }
    func stop() { text = nil }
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
    player.play(sample) { unlocked = true }
    try await awaitPronunciation(player, .idle)
    #expect(player.error == .unavailable)
    #expect(!unlocked)
    fake.refusal = nil
    player.play(sample) { unlocked = true }
    player.cancel(clear: true)
    await Task.yield()
    #expect(!unlocked)
    player.play(sample) { unlocked = true }
    try await awaitPronunciation(player, .idle)
    #expect(unlocked)
    #expect(fake.events == ["sample"])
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

    let shadow = ShadowFake()
    player.record(seconds: 6, shadow: shadow, track: "model")
    try await awaitPronunciation(player, .recording)
    #expect(shadow.text == "model")
    player.finish()
    #expect(shadow.text == nil)
    try await awaitPronunciation(player, .idle)
    player.record(seconds: 6, shadow: shadow, track: "model")
    try await awaitPronunciation(player, .recording)
    fake.onInterruption?()
    #expect(shadow.text == nil)
    shadow.available = false
    player.record(seconds: 6, shadow: shadow, track: "model")
    try await awaitPronunciation(player, .idle)
    #expect(player.missingShadowVoice)
}
