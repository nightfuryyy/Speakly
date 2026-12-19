import Foundation
import SpeaklyCore
import SpeaklyFeatures
import Testing

private func fixtureCatalog() throws -> LearningCatalog {
    let ios = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { file, _ in file.deletingLastPathComponent() }
    return try LearningCatalog.decode(Data(contentsOf: ios.appendingPathComponent("Generated/Learning/library.json")))
}

@Test func todayBundledTopicsKeepExactPublicIDsAndSafeAudio() throws {
    let lessons = try fixtureCatalog().decks.compactMap(\.speakingLesson)
    #expect(lessons.count == 22)
    for (slot, lesson) in lessons.enumerated() {
        #expect(lesson.id == "topic:topic-\(slot)")
        #expect(lesson.lines.count == 8)
        for (index, prompt) in lesson.lines.enumerated() {
            #expect(prompt.webSentenceID == "\(slot)-\(index)")
            #expect(!prompt.ipa.isEmpty && !prompt.vietnamese.isEmpty && !prompt.tipEN.isEmpty)
            #expect(prompt.audio == (slot == 0 ? "audio/cafe/0-\(index).mp3" : prompt.id))
        }
    }
    #expect(LearningCard.webSentenceID(for: "topic:topic-01:2") == nil)
    #expect(LearningCard.webSentenceID(for: "topic:topic-1:8") == nil)
    #expect(LearningCard.webSentenceID(for: "topic:topic-1:../../file") == nil)
}

private actor TopicCursor: LessonRepository {
    private let initial: Lesson
    private(set) var writes: [Position] = []
    private var firstSave: CheckedContinuation<Void, Never>?
    private var released = false

    init(_ initial: Lesson) { self.initial = initial }
    func load() -> Lesson { initial }
    func restore() -> Position? { nil }
    var waiting: Bool { firstSave != nil }

    func save(_ position: Position) async {
        if !released { await withCheckedContinuation { firstSave = $0 } }
        writes.append(position)
    }

    func release() {
        released = true
        let blocked = firstSave
        firstSave = nil
        blocked?.resume()
    }
}

@MainActor private final class TopicFakeAudio: PracticeAudio {
    var onInterruption: (@MainActor () -> Void)?
    private(set) var hasTake = false
    func playSample(_ path: String) async throws {}
    func replay() async throws {}
    func begin() async throws {}
    func finish() async throws { hasTake = true }
    func cancel() {}
    func clear() { hasTake = false }
}

@MainActor
@Test func todayTopicSwitchSerializesPositionAndInvalidatesPreviousTake() async throws {
    let topics = try fixtureCatalog().decks.compactMap(\.speakingLesson)
    let store = TopicCursor(topics[0])
    let model = PracticeModel(store: store, audio: TopicFakeAudio())
    await model.load()
    model.record()
    for _ in 0..<150 where model.mode != .recording { try await Task.sleep(for: .milliseconds(5)) }
    #expect(model.mode == .recording)
    #expect(!model.openLesson(topics[1], index: 0))
    model.stop()
    for _ in 0..<150 where model.mode != .idle { try await Task.sleep(for: .milliseconds(5)) }
    #expect(model.hasTake && model.shareableTakeID != nil)
    #expect(model.lastRecordedPromptID == topics[0].lines[0].id)
    let approvedTake = model.shareableTakeID
    #expect(model.openLesson(topics[0], index: 0) && model.hasTake)
    #expect(model.shareableTakeID == approvedTake && model.practice?.step == .replay)
    #expect(!model.openLesson(topics[1], index: 999))
    #expect(model.openLesson(topics[1], index: 3))
    #expect(!model.hasTake && model.shareableTakeID == nil)
    #expect(model.lastRecordedPromptID == topics[0].lines[0].id)

    for _ in 0..<150 {
        if await store.waiting { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    #expect(await store.waiting)
    await store.release()
    for _ in 0..<150 {
        if await store.writes.count == 2 { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    let writes = await store.writes
    #expect(writes.map(\.lessonID) == [topics[0].id, topics[1].id])
    #expect(writes.last?.lineID == topics[1].lines[3].id)

    // Saved Sentences and Progress pass this exact index back to Today.
    let finalIndex = topics[1].lines.count - 1
    let finalID = topics[1].lines[finalIndex].id
    #expect(model.openLesson(topics[1], index: finalIndex))
    model.navigate(back: false)
    #expect(model.practice?.step == .complete)
    #expect(model.openLesson(topics[1], index: finalIndex))
    #expect(model.practice?.current.id == finalID && model.practice?.step == .listen)
    #expect(!model.hasTake && model.shareableTakeID == nil)
    for _ in 0..<150 {
        if await store.writes.count == 5 { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    let finalWrites = await store.writes.suffix(3)
    #expect(finalWrites.allSatisfy { $0.lessonID == topics[1].id && $0.lineID == finalID })
    #expect(finalWrites.map(\.step) == [.listen, .complete, .listen])
}
