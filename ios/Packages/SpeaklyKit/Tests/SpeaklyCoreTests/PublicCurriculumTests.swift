import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import SpeaklyCore
@testable import SpeaklyServices
import Testing

private actor PublicFixtures: PublicCurriculumTransport {
    var calls: [String?] = []
    let responses: [Data]

    init(_ responses: [Data]) { self.responses = responses }

    func page(kind: CurriculumKind, after: String?, timeout: TimeInterval) throws -> Data {
        calls.append(after)
        guard calls.count <= responses.count else { throw PublicCurriculumError.unavailable }
        return responses[calls.count - 1]
    }
}

private func publicOffline() throws -> LearningCatalog {
    let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { url, _ in url.deletingLastPathComponent() }
    return try LearningCatalog.decode(Data(contentsOf: root.appendingPathComponent("Generated/Learning/library.json")))
}

private func publicPage(_ kind: CurriculumKind, rows: [Any], next: String? = nil,
                        skipped: Int = 0) throws -> Data {
    var page: [String: Any] = ["kind": kind.rawValue, "items": rows, "skipped": skipped, "next": NSNull()]
    if let next { page["next"] = next }
    return try JSONSerialization.data(withJSONObject: page)
}

private func publicLesson(_ name: String) -> [String: Any] {
    ["id": "lesson:" + name, "exercise": ["id": name, "title": "A repair", "question": "What changed?",
        "text": "I repaired it.", "tip": "Nói rõ.", "phrase": "repair", "meaning": "sửa"]]
}

@Test func publicWireEnvelopesAreTypedAndBoundedForAllKindNames() throws {
    #expect(CurriculumKind.allCases.count == 15)
    #expect(CurriculumKind.readable.count == 6)
    for kind in CurriculumKind.allCases {
        let id = kind.rawValue + ":abc-0_1"
        #expect(kind.validID(id))
        let cursor = "4294967295:" + id
        let wire = try publicPage(kind, rows: [], next: cursor, skipped: 1)
        let page = try CurriculumPage(wire, kind: kind)
        #expect(page.next == cursor && page.skipped == 1)
        for bad in ["0:other:a", "01:" + id, "-1:" + id, "4294967296:" + id,
                    "2:" + id + "&more", "0:" + id + "\n", "2:" + id + "/.."] {
            #expect(!kind.validCursor(bad))
        }
    }
    let over = try publicPage(.topic, rows: Array(repeating: 1, count: 25))
    let wrong = try publicPage(.lesson, rows: [])
    let skipped = try publicPage(.topic, rows: [1], skipped: 24)
    let incomplete = Data(#"{"kind":"topic","items":[]}"#.utf8)
    let flag = Data(#"{"kind":"topic","items":[],"next":null,"skipped":true}"#.utf8)
    for invalid in [over, wrong, skipped, incomplete, flag, Data(), Data(count: PublicCurriculum.pageLimit + 1)] {
        #expect(throws: PublicCurriculumError.invalidPage) { _ = try CurriculumPage(invalid, kind: .topic) }
    }
}

@Test func publicTransportOnlyFormsAnonymousGETsToTheFixedEndpoint() throws {
    let first = try DevicePublicCurriculum.request(kind: .topic, after: nil)
    let url = try #require(first.url)
    #expect(url.absoluteString == "https://speakly-redesign.vigilanthibiscus32.chatgpt.site/__speakly/content?kind=topic")
    #expect(first.httpMethod == "GET" && first.httpBody == nil)
    #expect(!first.httpShouldHandleCookies)
    for field in ["Authorization", "Cookie", "Origin", "Referer"] {
        #expect(first.value(forHTTPHeaderField: field) == nil)
    }
    let next = try DevicePublicCurriculum.request(kind: .lesson, after: "1:lesson:a")
    let nextURL = try #require(next.url)
    let components = try #require(URLComponents(url: nextURL, resolvingAgainstBaseURL: false))
    let values = components.queryItems?.compactMap { $0.value }
    #expect(values == ["lesson", "1:lesson:a"])
    #expect(throws: PublicCurriculumError.cursor) {
        _ = try DevicePublicCurriculum.request(kind: .topic, after: "1:topic:x&token=secret")
    }
    #expect(throws: PublicCurriculumError.unsupported) {
        _ = try DevicePublicCurriculum.request(kind: .film, after: nil)
    }
    let other = url.appendingPathComponent("another")
    for (origin, code, mime, length) in [(url, 302, "application/json", "4"), (other, 200, "application/json", "4"),
                                       (url, 401, "application/json", "4"), (url, 200, "text/html", "4"),
                                       (url, 200, "application/json", "393217")] {
        let headers = ["Content-Type": mime, "Content-Length": length]
        let response = try #require(HTTPURLResponse(url: origin, statusCode: code,
                                                   httpVersion: "HTTP/1.1", headerFields: headers))
        #expect(throws: PublicCurriculumError.unavailable) {
            try DevicePublicCurriculum.validate(response, request: first)
        }
    }
}

@Test func publicPagingSkipsDamagedRowsAndPreservesStableIDs() async throws {
    let offline = try publicOffline()
    let first = try publicPage(.lesson, rows: [publicLesson("new-one"), NSNull(), publicLesson("new-one")],
                               next: "1:lesson:new-one", skipped: 2)
    let second = try publicPage(.lesson, rows: [publicLesson("new-two"), publicLesson("../bad")])
    let fixture = PublicFixtures([first, second])
    let loaded = try await PublicCurriculum.read(.lesson, offline: offline, using: fixture)
    let calls = await fixture.calls
    #expect(calls == [nil, "1:lesson:new-one"])
    #expect(loaded.pages == 2 && loaded.skipped == 5)
    #expect(loaded.accepted == Set(["lesson:new-one", "lesson:new-two"]))
    #expect(loaded.decks.count == offline.matching(.speaking).count + 2)
    #expect(loaded.decks.last?.cards.last?.id == "lesson:new-two:model")
    #expect(loaded.decks.last?.cards.first?.answer == "I repaired it.")
}

@Test func publicFailedRefreshNeverDiscardsTheLastGoodSnapshot() async throws {
    let offline = try publicOffline()
    let good = try publicPage(.lesson, rows: [publicLesson("good")])
    var cache = PublicCurriculumCache()
    let original = try await PublicCurriculum.read(.lesson, offline: offline, using: PublicFixtures([good]))
    try cache.install(original)
    let first = try publicPage(.lesson, rows: [publicLesson("partial")], next: "1:lesson:partial")
    let other = try publicPage(.lesson, rows: [publicLesson("other")], next: "2:lesson:other")
    let blank = try publicPage(.lesson, rows: [])
    let incomplete = try publicPage(.lesson, rows: [publicLesson("partial")], skipped: 1)
    let invalid = Data(#"{"error":"not_configured"}"#.utf8)
    for pages in [[first], [first, first], [first, other, first], [blank], [first, invalid], [incomplete]] {
        let transport = PublicFixtures(pages)
        do {
            let value = try await PublicCurriculum.read(.lesson, offline: offline, using: transport)
            try cache.install(value)
            Issue.record("Should not replace the previous complete catalog")
        } catch {
            #expect(cache[.lesson]?.accepted == Set(["lesson:good"]))
        }
    }
    let many = try (0...PublicCurriculum.maxPages).map { i in
        try publicPage(.lesson, rows: [], next: "\(i):lesson:test")
    }
    let capped = PublicFixtures(many)
    await #expect(throws: PublicCurriculumError.overLimit) {
        _ = try await PublicCurriculum.read(.lesson, offline: offline, using: capped)
    }
    let counts = await capped.calls.count
    #expect(counts == PublicCurriculum.maxPages)
    cache.clear()
    #expect(cache[.lesson] == nil)
}

@Test func publicTopicsCannotShiftBundledBookmarksOrClipPositions() async throws {
    let offline = try publicOffline()
    func row(_ id: String, _ hint: Any) -> [String: Any] {
        let exercise: [String: Any] = ["name": "Tại chỗ làm", "level": "B1", "role": "Peer",
            "lines": [["Could you wait?", "kʊd", "Chờ chút nhé?", "Nhẹ nhàng"]],
            "questions": [["en": "What do you say?", "vi": "Bạn nói gì?", "hint": hint]]]
        return ["id": id, "exercise": exercise]
    }
    let data = try publicPage(.topic, rows: [row("topic:topic-0", 0), row("topic:a", 0),
                                           row("topic:b", true), row("topic:c", 1)])
    let set = try await PublicCurriculum.read(.topic, offline: offline, using: PublicFixtures([data]))
    #expect(set.accepted == Set(["topic:a"]))
    #expect(set.skipped == 3)
    #expect(set.decks.first?.cards.first?.bundledClip == "audio/cafe/0-0.mp3")
    let addition = try #require(set.decks.first { $0.id == "topic:a" }).cards[0]
    #expect(addition.webSentenceID == nil && addition.bundledClip == nil)
    #expect(set.decks.last?.cards.first?.answer == "Could you wait?")
}

@Test func publicAdaptersDoNotCarryStaleChecksOrProviderMetadata() async throws {
    let offline = try publicOffline()
    let passage: [String: Any] = ["title": "A new text", "lines": ["One.", "Two."], "level": "B1", "tip": "Chậm"]
    let reading = try #require(offline.matching(.reading).first)
    let data = try publicPage(.passage, rows: [["id": reading.id, "exercise": passage]])
    let loaded = try await PublicCurriculum.read(.passage, offline: offline, using: PublicFixtures([data]))
    #expect(loaded.decks.first?.cards.map(\.text) == ["One.", "Two."])
    #expect(loaded.decks.first?.cards.last?.answer == nil)

    let question = ["en": "What would you change?", "vi": "Bạn sẽ đổi gì?", "tip": "Nêu ví dụ.", "example": "I would test it."]
    let track: [String: Any] = ["id": "local-role", "title": "Việc làm", "titleEN": "untrusted",
                                "questions": Array(repeating: question, count: 6)]
    let bank = try publicPage(.interview, rows: [["id": "interview:local-role", "exercise": track]])
    let interviews = try await PublicCurriculum.read(.interview, offline: offline, using: PublicFixtures([bank]))
    #expect(interviews.tracks.last?.isValid == true)
    #expect(interviews.tracks.last?.titleEN == nil)

    let scene = ["id": "fix-issue", "title": "Discuss", "level": "B2", "role": "Peer", "category": "Work",
                 "line": "I fixed it.", "text": "I fixed it.", "tip": "Gọn", "phrase": "fixed",
                 "question": "What happened?", "goal": "Báo tin", "starter": "I", "answer": "I fixed it.", "recall": "Fix"]
    let sceneData = try publicPage(.situation, rows: [["id": "situation:fix-issue", "exercise": scene]])
    let routine = try await PublicCurriculum.read(.situation, offline: offline, using: PublicFixtures([sceneData]))
    #expect(routine.decks.last?.id == "routine:fix-issue")
    #expect(routine.decks.last?.cards.count == 4)

    let vocab = ["id": "dev-code-review", "topic": "dev", "level": "B2", "term": "code review",
                 "example": "I requested a code review.", "exampleVi": "Nhờ xem mã", "meaningVi": "xem lại mã",
                 "noteEn": "Say it slowly.", "noteVi": "Đọc chậm."]
    let wordData = try publicPage(.vocabulary, rows: [["id": "vocabulary:dev-code-review", "exercise": vocab]])
    let words = try await PublicCurriculum.read(.vocabulary, offline: offline, using: PublicFixtures([wordData]))
    let vocabularyCards = words.decks.flatMap(\.cards)
    let codeReview = vocabularyCards.first { $0.id == "vocabulary:dev-code-review" }
    let card = try #require(codeReview)
    #expect(card.gap == "I requested a _____.")
    #expect(card.accepts("Code review!"))
}


private struct DelayedCurriculum: PublicCurriculumTransport {
    func page(kind: CurriculumKind, after: String?, timeout: TimeInterval) async throws -> Data {
        try await Task.sleep(for: .seconds(5))
        return try publicPage(.lesson, rows: [publicLesson("late")])
    }
}

@Test func publicCancellationDoesNotPublishLateResults() async throws {
    let offline = try publicOffline()
    let request = Task {
        try await PublicCurriculum.read(.lesson, offline: offline, using: DelayedCurriculum())
    }
    request.cancel()
    await #expect(throws: CancellationError.self) { _ = try await request.value }
}

private actor SlowPages: PublicCurriculumTransport {
    let clock: AIClockFixture
    var timeouts: [TimeInterval] = []
    init(_ clock: AIClockFixture) { self.clock = clock }

    func page(kind: CurriculumKind, after: String?, timeout: TimeInterval) async throws -> Data {
        timeouts.append(timeout)
        let index = timeouts.count
        // Simulate a data source that returns a valid page after the deadline.
        try await clock.sleep(milliseconds: 11_000)
        return try publicPage(.lesson, rows: [publicLesson("slow\(index)")],
                              next: index < 4 ? "\(index):lesson:slow\(index)" : nil)
    }
}

@Test func publicRefreshSharesOneDeadlineAndLeavesUsableEarlierResults() async throws {
    let offline = try publicOffline()
    let prior = PublicFixtures([try publicPage(.lesson, rows: [publicLesson("original")])])
    var cache = PublicCurriculumCache()
    let good = try await PublicCurriculum.read(.lesson, offline: offline, using: prior)
    try cache.install(good)
    let clock = AIClockFixture()
    let source = SlowPages(clock)
    await #expect(throws: PublicCurriculumError.unavailable) {
        _ = try await PublicCurriculum.read(.lesson, offline: offline, using: source, clock: clock)
    }
    let limits = await source.timeouts
    #expect(limits == [12, 12, 8])
    #expect(cache[.lesson]?.accepted == good.accepted)
    #expect(!good.decks.isEmpty)
}
