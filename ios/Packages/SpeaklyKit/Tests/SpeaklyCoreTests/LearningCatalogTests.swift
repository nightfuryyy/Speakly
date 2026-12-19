import Foundation
import SpeaklyCore
import SpeaklyServices
import Testing

private var learningContent: URL {
    (0..<5).reduce(URL(fileURLWithPath: #filePath)) { file, _ in file.deletingLastPathComponent() }
        .appendingPathComponent("Generated/Learning")
}

private func learningFixture() throws -> LearningCatalog {
    try LearningCatalog.decode(Data(contentsOf: learningContent.appendingPathComponent("library.json")))
}

@Test func nativeLearningProjectionAndWebBookmarkIDs() throws {
    let library = try learningFixture()
    let cards = library.decks.flatMap(\.cards)
    #expect(library.decks.count == 168)
    #expect(cards.count == 768)
    #expect(Set(cards.map(\.id)).count == cards.count)
    #expect(Set(cards.compactMap(\.webSentenceID)).count == 176)
    #expect(cards.compactMap(\.bundledClip).count == 8)
    #expect(library.matching(.topic, goal: "work", level: "B2").map(\.id) == ["topic:topic-21"])
    #expect(library.matching(.topic, goal: "travel", level: "B2").map(\.id) == ["topic:topic-13"])
    #expect(library.matching(.topic, query: "COFFEE SHOP").count >= 1)
    #expect(library.matching(.topic, query: "đề xuất ra mắt").map(\.id) == ["topic:topic-21"])
    #expect(library.matching(.topic, query: "   ").count == 22)
    #expect(library.matching(.reply).flatMap(\.cards).count == 104)
    #expect(library.matching(.reading).count == 16)
    #expect(library.matching(.speaking).count == 24)
    #expect(library.matching(.roleplay).count == 3)
    #expect(library.matching(.routine).count == 74)
    #expect(library.matching(.vocabulary).count == 7)
    let sample = try #require(library.matching(.topic).first).cards[2]
    #expect(sample.bundledClip == "audio/cafe/0-2.mp3")
    #expect(sample.webSentenceID == "0-2")
    let prompt = LearningPromptStore(card: sample).load()
    #expect(prompt.lines[0].audio == sample.id)
    #expect(prompt.lines[0].english == sample.text)
    #expect(prompt.lines[0].vietnamese == sample.vi)
    let remote = try #require(library.matching(.reply).first).cards[0]
    #expect(remote.webSentenceID == nil && remote.bundledClip == nil)
}

@Test func librarySearchIntersectsGoalLevelAndVietnameseText() throws {
    let library = try learningFixture()
    let keyword = "đề xuất ra mắt"
    #expect(library.matching(.topic, goal: "work", level: "B2", query: keyword).map(\.id) == ["topic:topic-21"])
    // A real globally matching phrase may not leak through an incompatible
    // goal or level filter. Clearing only search must preserve other filters.
    #expect(library.matching(.topic, goal: "travel", level: "B2", query: keyword).isEmpty)
    #expect(library.matching(.topic, goal: "work", level: "A1", query: keyword).isEmpty)
    #expect(library.matching(.topic, goal: "travel", level: "B2", query: "").map(\.id) == ["topic:topic-13"])
}

@Test func learningGapAnswersRespectWebNormalization() throws {
    let vocabulary = try learningFixture().matching(.vocabulary).flatMap(\.cards)
    #expect(vocabulary.count == 42)
    for card in vocabulary {
        let phrase = try #require(card.phrase)
        #expect(card.accepts(phrase.uppercased() + "."))
        #expect(!card.accepts(""))
        #expect(!card.accepts(String(repeating: "a", count: 141)))
    }
    let based = try #require(vocabulary.first { $0.phrase == "I'm based in" })
    #expect(based.accepts(" I’m   BASED in! "))
    #expect(!based.accepts("I am based in"))
    let tradeoffs = try #require(vocabulary.first { $0.phrase == "weigh the trade-offs" })
    #expect(tradeoffs.accepts("weigh the trade‑offs"))
}

@Test func learningCursorBookmarksAndTurnBounds() throws {
    let library = try learningFixture()
    let dialogue = try #require(library.matching(.roleplay).first)
    let topic = try #require(library.matching(.topic).first)
    var state = LearningProgress()
    // The topic card in the Library and its quick reply on Today are independent cursors.
    let reply = try #require(library.replyDeck(for: topic.id))
    let travel = try #require(library.replyDeck(for: "topic:topic-1"))
    var separate = LearningProgress()
    separate.select(1, in: reply)
    separate.select(1, in: topic)
    separate.select(0, in: travel)
    let resumed = try JSONDecoder().decode(LearningProgress.self, from: JSONEncoder().encode(separate))
    #expect(resumed.index(reply) == 1 && resumed.index(topic) == 1 && resumed.index(travel) == 0)
    #expect(reply.cards[resumed.index(reply)].text == "What size would you like?")
    #expect(topic.cards[resumed.index(topic)].text == "What sizes do you have?")
    #expect(travel.cards[resumed.index(travel)].text == "Where are you flying today?")
    #expect(state.count(dialogue) == 4)
    state.select(4, in: dialogue)
    #expect(state.lastDeck == nil)
    state.setTurns(5, in: dialogue)
    state.select(4, in: dialogue)
    #expect(state.index(dialogue) == 4)
    state.setTurns(6, in: dialogue)
    #expect(state.count(dialogue) == 5)
    state.select(6, in: topic)
    state.toggleBookmark(topic.cards[6])
    #expect(state.cursor[topic.id] == topic.cards[6].id)
    #expect(state.index(dialogue) == 4)
    state.setTurns(3, in: dialogue)
    #expect(state.index(dialogue) == 0)
    #expect(state.index(topic) == 6)
    state.finish(dialogue)
    #expect(state.completed.contains(dialogue.id))
    #expect(state.lastDeck == nil)
    state.select(0, in: dialogue)
    #expect(!state.completed.contains(dialogue.id))
    state.toggleBookmark(topic.cards[6])
    #expect(state.bookmarks.isEmpty)
    state.select(-1, in: topic)
    #expect(state.index(topic) == 6)
}

@Test func fiveMinuteReviewsUseLocalDaysAndHints() throws {
    let deck = try #require(learningFixture().matching(.routine).first)
    let zone = try #require(TimeZone(secondsFromGMT: 7 * 3600))
    let evening = try #require(ISO8601DateFormatter().date(from: "2026-12-31T18:30:00Z"))
    var state = LearningProgress()
    state.schedule(deck, now: evening, timeZone: zone)
    #expect(state.reviewDates.isEmpty)
    #expect(LearningProgress.day(evening, timeZone: zone) == "2027-01-01")
    state.select(3, in: deck)
    state.schedule(deck, now: evening, timeZone: zone)
    #expect(state.reviewDates[deck.id] == "2027-01-02")
    let catalog = try learningFixture()
    #expect(state.nextRoutineDay(in: catalog) == "2027-01-02")
    let midnight = try #require(ISO8601DateFormatter().date(from: "2027-01-01T17:00:00Z"))
    #expect(LearningProgress.startOfDay("2027-01-02", timeZone: zone) == midnight)
    #expect(LearningProgress.startOfDay("2027-02-30", timeZone: zone) == nil)
    #expect(!state.due(deck, today: "2027-01-01"))
    #expect(state.due(deck, today: "2027-01-02"))
    #expect(state.completed.contains(deck.id))
    #expect(state.recommendedDays(deck) == 3)
    state.select(3, in: deck)
    state.schedule(deck, now: evening, timeZone: zone)
    #expect(state.reviewDates[deck.id] == "2027-01-04")
    state.select(2, in: deck)
    for _ in 0..<4 { state.usedHint(deck) }
    #expect(state.hints[deck.id] == 3)
    #expect(state.recommendedDays(deck) == 1)
    state.select(3, in: deck)
    state.schedule(deck, now: evening, timeZone: zone)
    #expect(state.hints[deck.id] == nil)
    #expect(state.reviewDates[deck.id] == "2027-01-02")
}

@Test func learningArchiveHasNoRepliesOrRecordings() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = LearningFileStore(content: learningContent, directory: directory)
    var progress = try await store.progress()
    #expect(progress == LearningProgress())
    let catalog = try await store.catalog()
    let deck = try #require(catalog.matching(.reply).last)
    progress.select(2, in: deck)
    progress.toggleBookmark(deck.cards[2])
    try await store.save(progress)
    let reopened = LearningFileStore(content: learningContent, directory: directory)
    let restored = try await reopened.progress()
    #expect(restored == progress)
    let file = directory.appendingPathComponent("speakly-learning-progress-v1.json")
    let data = try Data(contentsOf: file)
    let allowed = Set(["version", "cursor", "lastDeck", "completed", "bookmarks",
                       "reviewDates", "intervals", "hints", "turnCounts"])
    let fields = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    #expect(Set(fields.keys) == allowed)
    #expect(!String(decoding: data, as: UTF8.self).contains(deck.cards[2].text))
    try Data("malformed".utf8).write(to: file)
    await #expect(throws: (any Error).self) { _ = try await reopened.progress() }
    let original = try String(contentsOf: file, encoding: .utf8)
    #expect(original == "malformed")
}

@Test func learningCatalogRejectsDuplicateIDsAndOversize() throws {
    let data = try Data(contentsOf: learningContent.appendingPathComponent("library.json"))
    let altered = String(decoding: data, as: UTF8.self)
        .replacingOccurrences(of: "topic:topic-0:1", with: "topic:topic-0:0")
    #expect(throws: PracticeError.content) { _ = try LearningCatalog.decode(Data(altered.utf8)) }
    #expect(throws: PracticeError.content) { _ = try LearningCatalog.decode(Data(count: 1_000_001)) }
}

@Test func localMatchUsesOnlyScriptedLinesIncludingDraftsAndRoutineShadowing() throws {
    let library = try learningFixture()
    for deck in library.decks {
        for (index, card) in deck.cards.enumerated() {
            let expected: LocalFeedbackPrompt?
            switch deck.kind {
            case .routine:
                if index == 1 { expected = .reference(card.text) }
                else if index == 2 { expected = .freeResponse }
                else { expected = nil }
            case .reply, .roleplay: expected = .freeResponse
            case .reading, .speaking:
                expected = card.answer == nil ? .reference(card.text) : .freeResponse
            default: expected = .reference(card.text)
            }
            #expect(deck.feedbackPrompt(at: index) == expected)
        }
    }
    let target = try #require(LearningDraft.reading("I read aloud. Second line."))
    #expect(target.feedbackPrompt(at: 0) == .reference("I read aloud. Second line."))
    let free = try #require(LearningDraft.roleplay(goal: "Test", role: "Visitor", opening: "How are you?"))
    #expect(free.feedbackPrompt(at: 0) == .freeResponse)
    #expect(free.feedbackPrompt(at: -1) == nil)
}

@Test func directEntryKeepsContextAndResumesTheActualRoutine() throws {
    let library = try learningFixture()
    let topics = library.decks.filter { $0.kind == .topic }
    for topic in topics {
        #expect(library.replyDeck(for: topic.id)?.id == "reply:" + topic.id)
    }
    #expect(library.replyDeck(for: "unavailable-topic") == nil)
    let routine = try #require(library.decks.last(where: { $0.kind == .routine }))
    var progress = LearningProgress()
    progress.select(1, in: routine)
    let resumed = try #require(library.entryDeck(for: .routine, progress: progress, today: "2026-12-20"))
    #expect(resumed.id == routine.id)
    #expect(progress.index(resumed) == 1)
    let due = try #require(library.decks.first(where: { $0.kind == .routine && $0.id != routine.id }))
    progress.select(3, in: due)
    progress.schedule(due, tomorrow: true, now: Date(timeIntervalSince1970: 0), timeZone: TimeZone(secondsFromGMT: 0)!)
    progress.select(1, in: routine)
    let unrelated = try #require(library.decks.first(where: { $0.kind == .reading }))
    progress.select(1, in: unrelated)
    #expect(library.entryDeck(for: .routine, progress: progress, today: "2026-12-20", preferDue: true)?.id == due.id)
    #expect(library.entryDeck(for: .routine, progress: progress, today: "2026-12-20")?.id == routine.id)
    let reading = try #require(library.decks.first(where: { $0.kind == .reading }))
    #expect(reading.cards[0].targetSounds?.first?.sounds.isEmpty == false)
    #expect(reading.cards.last?.targetSounds == nil)
    let otherReading = try #require(library.decks.last(where: { $0.kind == .reading }))
    progress.select(1, in: reading)
    progress.select(2, in: otherReading)
    progress.select(0, in: routine)
    let restored = try JSONDecoder().decode(LearningProgress.self, from: JSONEncoder().encode(progress))
    #expect(library.entryDeck(for: .reading, progress: restored, today: "2026-12-20")?.id == otherReading.id)
    #expect(restored.index(otherReading) == 2)
}

@Test func randomSpeakingPromptRespectsResultsAndPrefersUnfinishedLessons() throws {
    let catalog = try learningFixture()
    let a = try #require(catalog.decks.first { $0.id == "lesson:work0" })
    let b = try #require(catalog.decks.first { $0.id == "lesson:work1" })
    var state = LearningProgress()
    state.finish(a)
    #expect(LearningCatalog.randomSpeakingPrompt(in: [a, b], completed: state.completed)?.id == b.id)
    #expect(LearningCatalog.randomSpeakingPrompt(in: [a], completed: state.completed)?.id == a.id)
    var prefs = SpeakingLibraryFilters()
    prefs.type = "audio" // No original audio is shipped for these text-only speaking lessons.
    #expect(LearningCatalog.randomSpeakingPrompt(in: catalog.speakingLessons(prefs, completed: state.completed),
                                               completed: state.completed) == nil)
    state.select(0, in: a) // Replay does not erase the web completion flag.
    #expect(state.completed.contains(a.id))
}

@MainActor private final class LearningWriteCounter { var total = 0 }

@Test @MainActor func onlySharedLearningWritesInvalidateTheOpenReviewRevision() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let database = ReviewSnapshotStore(directory: directory)
    let counter = LearningWriteCounter()
    let store = LearningFileStore(content: learningContent, directory: directory, transferStore: database,
                                  onSharedWrite: { counter.total += 1 })
    var progress = try await store.progress()
    let catalog = try await store.catalog()
    let reply = try #require(catalog.decks.first(where: { $0.kind == .reply }))
    progress.select(0, in: reply)
    try await store.save(progress)
    #expect(counter.total == 0)
    #expect(try await database.read().revision == nil)
    let prompt = try #require(catalog.decks.first(where: { $0.kind == .speaking }))
    progress.finish(prompt)
    try await store.save(progress)
    #expect(counter.total == 1)
    let committed = try await database.read()
    #expect(committed.revision != nil)
    try await store.save(progress)
    #expect(counter.total == 1)
    #expect(try await database.read().revision == committed.revision)
}
