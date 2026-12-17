import Foundation
import SpeaklyCore
import Testing
#if os(iOS)
@testable import SpeaklyFeatures
#endif

private func pronunciationBytes() throws -> Data {
    let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { url, _ in url.deletingLastPathComponent() }
    return try Data(contentsOf: root.appendingPathComponent("Fixtures/pronunciation-v60.json"))
}

@Test func frozenPronunciationLessonsDecode() throws {
    let value = try PronunciationCatalog.decode(pronunciationBytes())
    #expect(value.pairs.count == 26)
    #expect(value.pairs.flatMap(\.rounds).count == 78)
    #expect(value.guides.count == 37)
    #expect(value.words.count == 130)
    #expect(Set(value.words.map(\.id)).count == 130)
    #expect(value.drills.count == 142)
    #expect(value.guides["ɪ"]?.word == "ship")
    #expect(value.words.first?.id == "word:restaurant")
    #expect(value.words.first?.vi.reading?.closer == "RES-tơ-ran(t)")
    #expect(!value.words.contains { $0.id == "word:think" })
    #expect(value.matchingWords("WEDNESDAY", group: "").first?.vi.reading?.wrong == "WED-nes-đêi")
    #expect(value.matchingWords("hop dong", group: "").contains { $0.id == "word:contract" })
    #expect(value.matchingWords("", group: "workplace").count == 28)
    #expect(value.matchingWords("restaurant", group: "silent").isEmpty)
    #expect(value.matchingWords("zzzzzzzzzz", group: "").isEmpty)
    for row in value.words {
        let sample = row.sample(.word)
        #expect(sample.text == (row.nounContext ? row.phrase : row.word))
        #expect(sample.clip == row.clips[row.nounContext ? "phrase" : "word"])
        #expect(row.sample(.sentence).text == row.sentence)
    }
    #expect(value.words.filter(\.nounContext).count == 5)
}

@Test func malformedPronunciationDataDoesNotExposeInvalidSelection() throws {
    let original = try pronunciationBytes()
    var obj = try #require(JSONSerialization.jsonObject(with: original) as? [String: Any])
    var words = try #require(obj["words"] as? [[String: Any]])
    words[0]["stress"] = -1
    obj["words"] = words
    let bad = try JSONSerialization.data(withJSONObject: obj)
    #expect(throws: PracticeError.content) { try PronunciationCatalog.decode(bad) }
    #expect(throws: PracticeError.content) { try PronunciationCatalog.decode(Data(count: 1_500_001)) }
    #expect(throws: (any Error).self) { try PronunciationCatalog.decode(Data(original.prefix(50))) }
}

@Test func ipaRequiresTheCurrentWordAndOnlyCountsOnce() {
    var session = ContrastSession(roundID: "ɪ-i:0", target: 1)
    session.finishedPlayback(for: "ɪ-i:1")
    let premature = session.choose(1)
    #expect(premature == nil)
    session.finishedPlayback(for: session.roundID)
    let badIndex = session.choose(2)
    #expect(badIndex == nil)
    let miss = session.choose(0)
    #expect(miss == false)
    #expect(session.missed == ["ɪ-i:0"])
    let repeated = session.choose(1)
    #expect(repeated == nil)
    session.start(roundID: "ɪ-i:0", target: 0)
    #expect(!session.heard && session.chosen == nil)
    session.finishedPlayback(for: session.roundID)
    let retry = session.choose(0)
    #expect(retry == true)
    #expect(session.missed.isEmpty)
}

@Test func drillOptionsKeepTokenIDsWhenFilteringAndRetrying() throws {
    let data = try PronunciationCatalog.decode(pronunciationBytes())
    var session = SentencePractice()
    let row = try #require(data.drills.first { $0.id == "link-see-it" })
    #expect(row.options.map(\.value) == [2, 6])
    #expect(row.marked == [6, 7])
    #expect(row.join == 7)
    session.choose(1, for: row)
    #expect(session.answers.isEmpty)
    session.choose(6, for: row)
    session.choose(2, for: row)
    #expect(session.answers[row.id] == row.answer)
    let group = data.drills.filter { $0.mode == "rhythm" && $0.level == "A1" }
    #expect(group.count == 4)
    for other in group.dropFirst() { session.choose(other.answer, for: other) }
    #expect(session.next(in: group, after: 3) == group.first?.id)
    let first = try #require(group.first)
    session.choose(first.answer, for: first)
    #expect(session.next(in: group, after: 1) == nil)
    #expect(session.next(in: [], after: 0) == nil)
    session.clear(group)
    #expect(session.answers == [row.id: 6])
}

#if os(iOS)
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
}
#endif
