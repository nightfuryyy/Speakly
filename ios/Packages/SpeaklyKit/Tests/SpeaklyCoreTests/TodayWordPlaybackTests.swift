import Foundation
import SpeaklyCore
@testable import SpeaklyFeatures
import Testing

@Test func wordTokensRespectPunctuationContractionsAndNonEnglishTokens() {
    let parts = PracticeWordToken.inSentence("“Could” I hear well-known words, please? Isn’t 3rd @")
    #expect(parts.map(\.display) == ["“Could”", "I", "hear", "well-known", "words,", "please?", "Isn’t", "3rd", "@"])
    #expect(parts.map(\.spoken) == ["Could", "I", "hear", "well-known", "words", "please", "Isn’t", nil, nil])
}

private actor WordTestStore: LessonRepository {
    let lesson: Lesson
    private(set) var positions: [Position] = []
    init(lesson: Lesson) { self.lesson = lesson }
    func load() -> Lesson { lesson }
    func restore() -> Position? { nil }
    func save(_ value: Position) { positions.append(value) }
}

@MainActor private final class WordTestRecorder: PracticeAudio {
    var onInterruption: (@MainActor () -> Void)?
    private(set) var hasTake = false
    private(set) var beginCalls = 0
    func playSample(_ path: String) async throws {}
    func replay() async throws {}
    func begin() async throws { beginCalls += 1 }
    func finish() async throws { hasTake = true }
    func cancel() {}
    func clear() { hasTake = false }
}

@MainActor private final class InspectableWordPlayer: PracticeWordAudio {
    let recorder: any PracticeAudio = WordTestRecorder()
    private(set) var played: [String] = []
    private(set) var paces: [SamplePace] = []
    private(set) var stops = 0
    var waitForStop = false
    func play(word: String, pace: SamplePace) async throws {
        played.append(word)
        paces.append(pace)
        if waitForStop { try await Task.sleep(for: .seconds(10)) }
    }
    func stop() { stops += 1 }
}

@MainActor
@Test func wordPlaybackNeverMarksSentenceHeardOrWritesAndSharesBusyGate() async throws {
    let json = """
        {"id":"topic:topic-0","titleVI":"Cà phê","titleEN":"Coffee","level":"A1","lines":[
        """ + (0..<8).map { index in
            """
            {"id":"topic:topic-0:\(index)","english":"Could I, please?","ipa":"kʊd","vietnamese":"Xin phép.",
             "tipVI":"Nghe","tipEN":"Listen","audio":"audio/cafe/0-\(index).mp3"}
            """
        }.joined(separator: ",") + "]}"
    let lesson = try Lesson.decode(Data(json.utf8))
    let store = WordTestStore(lesson: lesson)
    let recorder = WordTestRecorder()
    let player = InspectableWordPlayer()
    let model = PracticeModel(store: store, audio: recorder, wordAudio: player)
    await model.load()
    model.playWord(at: 80)
    #expect(model.mode == .idle)
    model.playWord(at: 2)
    #expect(model.mode == .sample && model.playingWordIndex == 2)
    model.record()
    #expect(recorder.beginCalls == 0)
    #expect(!model.openLesson(lesson, index: 2))
    for _ in 0..<100 where model.mode != .idle { try await Task.sleep(for: .milliseconds(2)) }
    #expect(player.played == ["please"])
    #expect(model.playingWordIndex == nil)
    #expect(model.practice?.step == .listen)
    #expect(model.shareableTakeID == nil)
    #expect(await store.positions.isEmpty)

    for pace in [SamplePace.half, .relaxed, .brisk] {
        model.playWord(at: 2, pace: pace)
        for _ in 0..<100 where model.mode != .idle { try await Task.sleep(for: .milliseconds(2)) }
    }
    #expect(player.paces == [.normal, .half, .relaxed, .normal])
    #expect(player.played == Array(repeating: "please", count: 4))
    #expect(model.practice?.step == .listen)
    #expect(await store.positions.isEmpty)

    player.waitForStop = true
    model.playWord(at: 1, pace: .half)
    for _ in 0..<100 where player.played.count < 5 { try await Task.sleep(for: .milliseconds(2)) }
    model.interrupt()
    #expect(player.stops == 1)
    #expect(model.mode == .idle && model.playingWordIndex == nil)
    #expect(model.practice?.step == .listen)
    #expect(await store.positions.isEmpty)
}
