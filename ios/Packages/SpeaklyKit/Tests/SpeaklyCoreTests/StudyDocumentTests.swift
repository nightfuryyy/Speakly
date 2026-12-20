import Foundation
import SpeaklyCore
@testable import SpeaklyServices
import Testing

private var studyRow: [String: String] {
    ["title": "Đồng nghiệp 👋", "question": "What is \"right\"?", "text": "A/B\nC!",
     "tip": "Đọc lại.", "phrase": "right", "meaning": "đúng"]
}

private func wire(_ rows: [[String: String]]) throws -> Data {
    try JSONSerialization.data(withJSONObject: ["format": "speakly-study-1", "lessons": rows])
}

@Test func studyHashUsesWebUTF16AndJSONEscapes() throws {
    let pack = try StudyPack(data: wire([studyRow, studyRow]))
    #expect(pack.lessons.map(\.id) == ["item-yrob5l-0", "item-yrob5l-1"])
    #expect(pack.repeated == 1)
    #expect(pack.lessons[0].level == "B1" && pack.lessons[0].category == "Công việc")
    #expect(pack.lessons[0].card(.answer).text == "What is \"right\"?")
    #expect(pack.lessons[0].card(.shadow).text == "A/B\nC!")
    #expect(pack.lessons[0].card(.shadow).webSentenceID == nil)
    let pack2 = try StudyPack(data: pack.normalizedData())
    #expect(pack2.ids == pack.ids)
}

@Test func studyBoundsAndWholeFileRejection() throws {
    let maximum = try StudyPack(data: wire(Array(repeating: studyRow, count: 100)))
    #expect(maximum.lessons.count == 100)
    for key in studyRow.keys {
        for invalid in [" \t", String(repeating: "a", count: 1_801)] {
            var row = studyRow
            row[key] = invalid
            let bytes = try wire([studyRow, row])
            #expect(throws: StudyDocumentIssue.malformed) { _ = try StudyPack(data: bytes) }
        }
    }
    let empty = try wire([])
    let extra = try wire(Array(repeating: studyRow, count: 101))
    #expect(throws: StudyDocumentIssue.malformed) { _ = try StudyPack(data: empty) }
    #expect(throws: StudyDocumentIssue.malformed) { _ = try StudyPack(data: extra) }
    #expect(throws: StudyDocumentIssue.tooLarge) { _ = try StudyPack(data: Data(count: 16_000_001)) }
    #expect(throws: StudyDocumentIssue.unsupported) { _ = try StudyPack(data: Data("{}".utf8)) }
}

@Test func studyRestrictsOriginAndRejectsNonAudio() throws {
    var row = studyRow
    for bad in ["http://drive.google.com/a", "https://drive.google.com.invalid/a", "file:///tmp/doc",
                "https://docs.google.com@invalid.test/a", "https://drive.google.com:3000/a"] {
        row["url"] = bad
        let bytes = try wire([row])
        #expect(throws: StudyDocumentIssue.unsafeSource) { _ = try StudyPack(data: bytes) }
    }
    row["url"] = "https://docs.google.com/document/d/example"
    for unsupported in ["data:text/plain;base64,QQ==", "data:audio/mpeg;base64,QQ==", "relative.mp3"] {
        row["audio"] = unsupported
        let bytes = try wire([row])
        #expect(throws: StudyDocumentIssue.invalidAudio) { _ = try StudyPack(data: bytes) }
    }
    // A synthetic header checks import and search only, not decoder/playback success.
    row["audio"] = "data:audio/mpeg;base64," + Data("ID3syntheticHeader".utf8).base64EncodedString()
    row["extra"] = "DROP-UNRECOGNIZED-FIELDS"
    row["level"] = "A2"
    row["category"] = "Phỏng vấn"
    let pack = try StudyPack(data: wire([studyRow, row]))
    #expect(pack.audioCount == 1)
    let normalized = try pack.normalizedData()
    #expect(!String(decoding: normalized, as: UTF8.self).contains("DROP-UNRECOGNIZED-FIELDS"))
    var filters = StudyFilters()
    filters.query = "dong nghiep"
    filters.category = "Phỏng vấn"
    filters.level = "A2"
    filters.type = .audio
    #expect(pack.matching(filters, done: []).map(\.id) == ["item-yrob5l-1"])
    filters.unfinished = true
    #expect(pack.matching(filters, done: ["item-yrob5l-1"]).isEmpty)
}

@Test func previewDoesNotSaveOrDeleteTheSourceAndStaleWritesFail() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let original = folder.appendingPathComponent("demo.json")
    let data = try wire([studyRow])
    try data.write(to: original)
    let store = LocalStudyDocuments(directory: folder, reader: StudyDocumentReader())
    let pack = try await store.preview(file: original)
    let untouched = try await store.saved()
    #expect(untouched == nil)
    let first = try await store.retain(pack, expected: nil)
    let done = try await store.complete(pack.lessons[0].id, expected: first.revision)
    #expect(done == pack.ids)
    let again = try await store.retain(pack, expected: first.revision)
    #expect(again.revision == first.revision && again.done == done)
    let reopened = try await LocalStudyDocuments(directory: folder).saved()
    #expect(reopened?.done == done)
    let bad = folder.appendingPathComponent("wrong.json")
    try Data("{}".utf8).write(to: bad)
    await #expect(throws: StudyDocumentIssue.unsupported) { _ = try await store.preview(file: bad) }
    let same = try await store.saved()
    #expect(same?.revision == first.revision)
    let secondPack = try StudyPack(data: wire([studyRow, studyRow]))
    let second = try await store.retain(secondPack, expected: first.revision)
    await #expect(throws: StudyDocumentIssue.stale) { try await store.remove(expected: first.revision) }
    #expect(second.done.isEmpty)
    try await store.remove(expected: second.revision)
    let afterRemoval = try await store.saved()
    #expect(afterRemoval == nil)
    let retained = try Data(contentsOf: original)
    #expect(retained == data)
}


@Test func interruptedDeleteFinishesOnRelaunchAndKeepsUnrelatedFiles() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = LocalStudyDocuments(directory: folder)
    let pack = try StudyPack(data: wire([studyRow]))
    let first = try await store.retain(pack, expected: nil)
    let root = folder.appendingPathComponent("PrivateStudy-v1")
    let index = root.appendingPathComponent("index.json")
    let archive = root.appendingPathComponent(first.revision.uuidString + ".json")
    let marker = root.appendingPathComponent("removed-" + first.revision.uuidString + ".json")
    let unrelated = root.appendingPathComponent(UUID().uuidString + ".json")
    let bytes = Data("unrelated".utf8)
    try bytes.write(to: unrelated)
    // Power cut after the index has moved but before data removal.
    try FileManager.default.moveItem(at: index, to: marker)
    let reopened = LocalStudyDocuments(directory: folder)
    let snapshot = try await reopened.saved()
    #expect(snapshot == nil)
    #expect(!FileManager.default.fileExists(atPath: archive.path))
    #expect(!FileManager.default.fileExists(atPath: marker.path))
    #expect(try Data(contentsOf: unrelated) == bytes)
    let replacement = try await reopened.retain(pack, expected: nil)
    #expect(replacement.revision != first.revision)
    #expect(try await reopened.saved()?.revision == replacement.revision)
}

@Test func siteLibraryUsesOnlyOwnerRoutesAndRejectsInvalidTracks() throws {
    let login = try OwnerLibrary.Route.login.request(input: Data("{}".utf8))
    #expect(login.url?.path == "/__speakly/owner-auth/login")
    #expect(login.httpMethod == "POST")
    #expect(login.value(forHTTPHeaderField: "Origin") == OwnerLibrary.origin)
    #expect(login.value(forHTTPHeaderField: "x-speakly") == "owner-auth")
    #expect(try OwnerLibrary.Route.track(1).request().url?.path == "/__speakly/private-audio/1.mp3")
    #expect(throws: OwnerIssue.self) { try OwnerLibrary.Route.track(201).request() }
    #expect(throws: OwnerIssue.self) { try OwnerLibrary.Route.text.request(input: Data()) }
    let track = #"{"id":1,"seconds":10,"group":"tech","vi":"a","en":"b","source":"c","line":"d","ready":true}"#
    func data(_ state: String) -> Data {
        Data("{\"availability\":{\"state\":\"\(state)\"},\"rows\":[\(track)]}".utf8)
    }
    #expect(try OwnerLibrary.tracks(data("confirmed")).count == 1)
    #expect(throws: OwnerIssue.self) { try OwnerLibrary.tracks(data("stale")) }
}
