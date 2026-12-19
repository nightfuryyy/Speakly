import Foundation
import SpeaklyCore
import SpeaklyServices
import Testing

private func studioFixture() throws -> [[String: Any]] {
    let ios = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { path, _ in path.deletingLastPathComponent() }
    let bytes = try Data(contentsOf: ios.appendingPathComponent("Fixtures/studio-v60-wire.json"))
    return try #require(try JSONSerialization.jsonObject(with: bytes) as? [[String: Any]])
}

private func bytes(_ json: [String: Any]) throws -> Data {
    try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys, .withoutEscapingSlashes])
}

@Test func studioFixturesNormalizeAllTenV60Modes() throws {
    let fixtures = try studioFixture()
    #expect(fixtures.count == 10)
    let normalized = try fixtures.map { fixture in
        let data = try bytes(fixture)
        let parsed = try StudioExercise.read(data)
        #expect(try parsed.export() == data)
        return parsed
    }
    #expect(normalized.map(\.mode) == StudioMode.allCases)
    let song = try #require(normalized.last)
    guard case .song(let score) = song.activity else { Issue.record("Expected song"); return }
    #expect(score.blankWord(in: 0) == "day")
    #expect(score.lineWithBlank(at: 0) == "Start the _____ at noon")
}

@Test func studioRejectsPoisonedFieldsAndDropsUntrustedMetadata() throws {
    let fixtures = try studioFixture()
    var item = fixtures[1]
    item["transcript"] = "private-placeholder"
    let projected = try StudioExercise.read(bytes(item)).export()
    #expect(!String(decoding: projected, as: UTF8.self).contains("placeholder"))
    var unsafe = item
    unsafe["title"] = "<unknown>"
    #expect(throws: StudioIssue.invalidExercise) { _ = try StudioExercise.read(bytes(unsafe)) }
    unsafe["title"] = "A lesson containing gsk_NOT_A_REAL_UNIT_TEST_SECRET"
    #expect(throws: StudioIssue.sensitiveText) { _ = try StudioExercise.read(bytes(unsafe)) }

    var song = fixtures[9]
    var songBody = try #require(song["payload"] as? [String: Any])
    songBody["blanks"] = [1, 2, 2, 2] // the article in line one
    song["payload"] = songBody
    #expect(throws: StudioIssue.invalidExercise) { _ = try StudioExercise.read(bytes(song)) }

    var quiz = fixtures[7]
    var quizBody = try #require(quiz["payload"] as? [String: Any])
    var questions = try #require(quizBody["questions"] as? [[String: Any]])
    questions[0]["correct"] = true // Boolean is not the zero-based numeric index.
    quizBody["questions"] = questions
    quiz["payload"] = quizBody
    #expect(throws: StudioIssue.invalidExercise) { _ = try StudioExercise.read(bytes(quiz)) }
}

private actor StudioMockProvider {
    private(set) var requests: [StudioTextPrompt] = []
    private(set) var counts: [Int] = []
    let duplicate: Bool

    init(duplicate: Bool = false) { self.duplicate = duplicate }

    func send(_ request: StudioTextPrompt) throws -> String {
        requests.append(request)
        let input = try #require(try JSONSerialization.jsonObject(with: Data(request.user.utf8)) as? [String: Any])
        let prior = try #require(input["excludedTerms"] as? [String])
        let terms = ["pear", "apple", "plum", "peach", "lemon", "grape", "lime", "mango", "melon", "papaya", "cherry"]
        let offset = duplicate ? 0 : prior.count
        let size = min(terms.count - prior.count, 10)
        let content = terms[offset..<(offset + size)].map {
            ["term": $0, "meaningVi": "một loại quả", "sentence": "The \($0) tastes very sweet.",
             "sentenceVi": "Quả này rất ngọt."]
        }
        return String(decoding: try bytes(["title": "Fruit words", "titleVi": "Từ vựng về các loại quả",
                                            "payload": ["items": content]]), as: UTF8.self)
    }

    func progress(_ value: Int) { counts.append(value) }
}

@Test func studioBatchesAndNeverPublishesPartialOrDuplicateLessons() async throws {
    let provider = StudioMockProvider()
    let request = StudioDraft(mode: .topic, level: .b1, topic: "Fruit", count: 11)
    let result = try await StudioEngine.generate(request) { prompt in
        try await provider.send(prompt)
    } progress: { done, _ in await provider.progress(done) }
    guard case .topic(let terms) = result.activity else { Issue.record("Expected topic"); return }
    #expect(terms.count == 11)
    #expect(await provider.counts == [10, 11])
    let calls = await provider.requests
    #expect(calls.count == 2)
    #expect(calls[0].system.contains("exactly 10 distinct terms"))
    #expect(calls[1].system.contains("exactly 1 distinct terms"))
    #expect(calls[1].user.contains("papaya"))
    let duplicate = StudioMockProvider(duplicate: true)
    await #expect(throws: StudioIssue.invalidExercise) {
        _ = try await StudioEngine.generate(request, send: { prompt in try await duplicate.send(prompt) })
    }
    let invalid = StudioDraft(mode: .topic, level: .b1, topic: "Fruit", count: 51)
    let neverRun = StudioMockProvider()
    await #expect(throws: StudioIssue.badCount) {
        _ = try await StudioEngine.generate(invalid, send: { prompt in try await neverRun.send(prompt) })
    }
    #expect(await neverRun.requests.isEmpty)
}

@Test func studioFilePreviewAndLocalShelfStaySeparate() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let shelf = LocalStudioShelf(directory: directory)
    let example = try #require(try studioFixture().first)
    let path = directory.appendingPathComponent("synthetic.json")
    try bytes(example).write(to: path)
    #expect(try await shelf.saved().isEmpty)
    let preview = try await shelf.prepareFile(at: path)
    #expect(try await shelf.saved().isEmpty)
    let saved = try await shelf.save(preview)
    #expect(try await shelf.save(preview).id == saved.id)
    let reopened = LocalStudioShelf(directory: directory)
    #expect(try await reopened.saved() == [saved])
    try await reopened.remove(id: saved.id)
    #expect(try await reopened.saved().isEmpty)
}

@Test func assistantSeparatesOfflineHelpAndDraftsFromLanguageRequests() throws {
    let state = StudioGuide.Context(page: .pronunciation, step: .recording)
    let local = try StudioGuide.local("Làm sao để lưu câu trong Luyện nói?", english: false, context: state)
    guard case .instruction(let manual) = local else { Issue.record("Expected local save guide"); return }
    #expect(manual.contains("nút lưu"))
    #expect(!manual.contains("Bạn đang"))
    let request = try StudioGuide.local("Tạo 51 thành ngữ B1 về công việc", english: false, context: state)
    guard case .draft(let draft) = request else { Issue.record("Expected draft"); return }
    #expect(draft.mode == .topic && draft.count == 51)
    #expect(throws: StudioIssue.badCount) { _ = try draft.validated() }

    let coaching = try StudioGuide.local("Phương pháp luyện nghe nào hiệu quả?", english: false, context: state)
    guard case .instruction(let advice) = coaching else { Issue.record("Expected offline exercise"); return }
    #expect(advice.contains("chép một câu"))
    #expect(!advice.contains("Bạn đang"))

    let prompt = try StudioGuide.prompt(for: "Dịch từ resilient", english: false, context: state)
    #expect(!prompt.system.contains("Current page:"))
    #expect(prompt.system.contains("General American IPA"))
    #expect(try StudioGuide.local("Dịch từ resilient", english: false, context: state) == .external)
    let contextual = try StudioGuide.local("Bây giờ học gì?", english: false, context: state)
    guard case .instruction(let next) = contextual else { Issue.record("Expected local next step"); return }
    #expect(next.contains("dừng ghi âm"))
}

@Test func assistantDoesNotInventScreenStateOrIPA() throws {
    let answer = try StudioGuide.interpret(
        #"{"answer":"Bạn đang ở trang Luyện nói. Từ này nghĩa là kiên cường.","ipa":"/rɪˈzɪliənt/"}"#,
        question: "Dịch từ resilient")
    #expect(answer.text == "Từ này nghĩa là kiên cường.")
    #expect(answer.ipa == "/rɪˈzɪliənt/")
    let unusable = try StudioGuide.interpret(#"{"answer":"Kiên cường.", "ipa":"not IPA"}"#,
                                             question: "Dịch từ resilient")
    #expect(unusable.ipa == nil)
    #expect(StudioGuide.expectsIPA(for: "Dịch từ resilient"))
    for (question, ipa) in [("Resilient có nghĩa gì?", "/rɪˈzɪliənt/"),
                            ("Meaning of resilient", "/rɪˈzɪliənt/"),
                            ("What’s the meaning of break even?", "/breɪk ˈiːvən/"),
                            ("“Break even” có nghĩa gì?", "/breɪk ˈiːvən/")] {
        let response = #"{"answer":"A definition.","ipa":"\#(ipa)"}"#
        #expect(StudioGuide.expectsIPA(for: question))
        #expect(try StudioGuide.local(question, english: true) == .external)
        #expect(try StudioGuide.interpret(response, question: question).ipa == ipa)
    }
    let unsolicited = #"{"answer":"A translation.","ipa":"/breɪk/"}"#
    for question in ["Dịch câu sau: We need a break.", "Translate this sentence: We need a break.",
                     "Câu “We need a break” có nghĩa gì?", "Meaning of this paragraph: We need a break.",
                     "How do I save a sentence in Speaking?"] {
        #expect(!StudioGuide.expectsIPA(for: question))
        #expect(try StudioGuide.interpret(unsolicited, question: question).ipa == nil)
    }
    #expect(throws: StudioIssue.sensitiveText) {
        _ = try StudioGuide.prompt(for: "Dịch gsk_NOT_A_REAL_UNIT_TEST_SECRET", english: false)
    }
}

@Test func studioCancellationAfterOneBatchStopsBeforeSendingAnother() async {
    let provider = StudioMockProvider()
    let work = Task {
        try await StudioEngine.generate(StudioDraft(mode: .topic, topic: "Fruit", count: 11),
                                        send: { prompt in try await provider.send(prompt) },
                                        progress: { _, _ in withUnsafeCurrentTask { $0?.cancel() } })
    }
    await #expect(throws: CancellationError.self) { _ = try await work.value }
    #expect(await provider.requests.count == 1)
}

@Test func assistantUsesObservedStepsAndDoesNotGuessWhenContextIsMissing() throws {
    let ready = StudioGuide.Context(page: .today, step: .readyToSpeak)
    let active = StudioGuide.Context(page: .today, step: .recording)
    let compare = StudioGuide.Context(page: .today, step: .reviewing)
    let ask = "Bước tiếp theo?"
    guard case .instruction(let readyText) = try StudioGuide.local(ask, english: false, context: ready),
          case .instruction(let activeText) = try StudioGuide.local(ask, english: false, context: active),
          case .instruction(let compareText) = try StudioGuide.local(ask, english: false, context: compare),
          case .instruction(let unknown) = try StudioGuide.local(ask, english: false) else {
        Issue.record("Context questions should be handled locally")
        return
    }
    #expect(readyText.contains("Bấm Ghi âm"))
    #expect(!readyText.contains("dừng ghi âm"))
    #expect(activeText.contains("dừng ghi âm"))
    #expect(compareText.contains("đối chiếu với câu mẫu"))
    #expect(!compareText.contains("đến hạn"))
    #expect(unknown.contains("chưa biết"))
    #expect(!unknown.contains("Bạn đang ở"))
    let sample = try StudioGuide.local("How should I prepare for my next lesson on Tuesday?",
                                       english: true, context: active)
    #expect(sample == .external)
    let result = try StudioGuide.interpret(
        #"{"answer":"You are currently on the pronunciation screen. Try one short exercise.","ipa":null}"#,
        question: "Which current page am I on?")
    #expect(result.text == "Try one short exercise.")
    let literal = try StudioGuide.interpret(
        #"{"answer":"You're in good shape. This means you are healthy.","ipa":null}"#,
        question: "Explain this sentence")
    #expect(literal.text.hasPrefix("You're in good shape."))
}

@Test func studioValidatesLiveTopicCountWithoutReusingAnEarlierValue() {
    #expect(StudioDraft.topicCount(from: "1") == 1)
    #expect(StudioDraft.topicCount(from: "50") == 50)
    #expect(StudioDraft.topicCount(from: " 8 ") == 8)
    #expect(StudioDraft.topicCount(from: "５０") == 50)
    for invalid in ["", " ", "0", "51", "7.5", "7,5", "10 - 20", "5x", "-5", "99999999999"] {
        #expect(StudioDraft.topicCount(from: invalid) == nil)
    }
}

@Test func assistantPreservesExplicitTopicQuantityAndCEFRWithoutChangingTheRequestedMode() throws {
    let topics: [(String, StudioMode, StudioLevel, Int)] = [
        ("Tạo 1 thành ngữ A1", .topic, .a1, 1),
        ("Create 8 B1 idioms about work", .topic, .b1, 8),
        ("Hãy tạo 8 CEFR B1 thành ngữ về công việc", .topic, .b1, 8),
        ("Create 50 C2 idioms about work", .topic, .c2, 50),
        ("Tạo bài nghe và nói về công việc, gồm 9 mục ở trình độ B2.", .topic, .b2, 9),
        ("Create 5 idioms about vitamin B12", .topic, .b1, 5),
        ("Tạo 10 từ vựng về phỏng vấn trình độ A2", .topic, .a2, 10),
        ("Tạo bài luyện đọc B2 về các loài động vật", .reading, .b2, 10),
        ("Tạo bài nghe chép về từ vựng công việc trình độ C1", .dictation, .c1, 10),
        ("Tạo bài hát về đi làm trình độ A1", .song, .a1, 10),
    ]
    for (question, mode, level, count) in topics {
        let result = try StudioGuide.local(question, english: false)
        guard case .draft(let draft) = result else {
            Issue.record("Expected a draft for: \(question)")
            continue
        }
        #expect(draft.mode == mode)
        #expect(draft.level == level)
        #expect(draft.count == count)
        #expect(try draft.validated() == draft)
    }
    for (question, expected) in [("Tạo 0 thành ngữ B1", 0),
                                 ("Create 51 idioms at C1", 51), ("Tạo -5 thành ngữ B1", -5)] {
        guard case .draft(let draft) = try StudioGuide.local(question, english: false) else {
            Issue.record("Expected an editable draft holding the invalid requested integer")
            continue
        }
        #expect(draft.count == expected)
        #expect(throws: StudioIssue.badCount) { _ = try draft.validated() }
    }
    #expect(throws: StudioIssue.badLevel) {
        _ = try StudioGuide.local("Create 8 B3 idioms", english: true)
    }
    #expect(throws: StudioIssue.badLevel) {
        _ = try StudioGuide.local("Tạo 8 thành ngữ C2 về công việc, trình độ B1", english: false)
    }
    for invalid in ["Create 7.5 idioms", "Tạo 7,5 thành ngữ", "Create 10–20 idioms"] {
        #expect(throws: StudioIssue.badCount) { _ = try StudioGuide.local(invalid, english: true) }
    }
}

@Test func savedStudioScenarioStartsWithItsValidatedPromptAndNeverBecomesAnotherMode() throws {
    var counts = 0
    for row in try studioFixture() {
        let exercise = try StudioExercise.read(bytes(row))
        if exercise.mode == .speaking {
            let deck = try #require(LearningDraft.savedConversation(exercise))
            guard case .drill(let original) = exercise.activity else { throw StudioIssue.invalidExercise }
            #expect(deck.isDraft && deck.kind == .roleplay)
            #expect(deck.cards.first?.text == original.instruction.english)
            #expect(deck.cards.allSatisfy { $0.webSentenceID == nil })
            #expect(deck.feedbackPrompt(at: 0) == .freeResponse)
            counts += 1
        } else {
            #expect(LearningDraft.savedConversation(exercise) == nil)
        }
    }
    #expect(counts == 1)
}
