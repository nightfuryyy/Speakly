#if DEBUG && targetEnvironment(simulator) && !INSTALL_A
import Foundation
import SpeaklyCore
import SpeaklyServices

/// Transport and picker replacements only; the real views, content
/// validators, search, cache, practice and cancellation paths still run.
struct SimulatorLessonFixtures {
    let publicSource: (any PublicCurriculumTransport)?
    let publicStore: (any LearningStore)?
    let documents: (any StudyDocumentStore)?
    let selection: URL?

    static func make() -> Self? {
        let arguments = ProcessInfo.processInfo.arguments
        guard arguments.contains("-uiTesting"), let index = arguments.firstIndex(of: "-fixtureRun"),
              arguments.indices.contains(index + 1), UUID(uuidString: arguments[index + 1]) != nil
        else { return nil }
        let publicEnabled = arguments.contains("-curriculumLessonFixture")
        let documentsEnabled = arguments.contains("-studyDocumentFixture")
        guard publicEnabled || documentsEnabled else { return nil }
        let selected = URL(fileURLWithPath: "/__speakly-synthetic-study-file__/selected.json", isDirectory: false)
        return Self(publicSource: publicEnabled ? SimulatorPublicLessonPages() : nil,
                    publicStore: publicEnabled ? SimulatorPublicLessonStore() : nil,
                    documents: documentsEnabled ? SimulatorStudyPackStore(selected: selected) : nil,
                    selection: documentsEnabled ? selected : nil)
    }
}

/// Reuse the actual bundled projection without reading or writing
/// a progress file or using a network connection.
private actor SimulatorPublicLessonStore: LearningStore {
    private var progressState = LearningProgress()
    func catalog() throws -> LearningCatalog {
        let fixture = Bundle.main.bundleURL.appendingPathComponent("Learning/library.json")
        return try LearningCatalog.decode(Data(contentsOf: fixture))
    }
    func progress() -> LearningProgress { progressState }
    func save(_ value: LearningProgress) { progressState = value }
}

private actor SimulatorPublicLessonPages: PublicCurriculumTransport {
    private var refreshes = 0
    private let cursor = "1:topic:qa-remote-alpha"

    func page(kind: CurriculumKind, after: String?, timeout: TimeInterval) async throws -> Data {
        guard kind == .topic else { throw PublicCurriculumError.unsupported }
        if after == nil { refreshes += 1 }
        switch (refreshes, after) {
        case (1, nil):
            return try wire("qa-remote-alpha", "Synthetic study Alpha", "Please label the first box.",
                            next: cursor, skipped: 1)
        case (1, .some(let token)) where token == cursor:
            return try wire("qa-remote-beta", "Synthetic study Beta", "The blue folder is ready.")
        case (2, nil):
            throw URLError(.notConnectedToInternet)
        case (3, nil):
            // Act like a provider returning during cancellation. The lesson
            // selected by the user must retain its cached text and position.
            try? await Task.sleep(for: .seconds(25))
            return try wire("qa-remote-beta", "Synthetic study Beta", "A late response must not replace this lesson.")
        default:
            throw PublicCurriculumError.invalidPage
        }
    }

    private func wire(_ id: String, _ name: String, _ line: String,
                      next: String? = nil, skipped: Int = 0) throws -> Data {
        let exercise: [String: Any] = [
            "name": name, "level": "A2", "role": "Coworker",
            "lines": [[line, "ðə", "Thư mục đã sẵn sàng.", "Đọc cả câu."]],
            "questions": [["en": "What is ready?", "vi": "Cái gì sẵn sàng?", "hint": 0]]
        ]
        let rows: [[String: Any]] = [["id": "topic:" + id, "exercise": exercise]]
        var page: [String: Any] = ["kind": "topic", "next": NSNull(), "skipped": skipped, "items": rows]
        if let next { page["next"] = next }
        return try JSONSerialization.data(withJSONObject: page)
    }
}

private actor SimulatorStudyPackStore: StudyDocumentStore {
    private let selected: URL
    private let revision = UUID()
    private var attempts = 0
    private var kept: StudyPack?

    init(selected: URL) { self.selected = selected }

    func preview(file: URL) async throws -> StudyPack {
        guard file == selected else { throw StudyDocumentIssue.unsupported }
        attempts += 1
        switch attempts {
        case 1:
            // Ignore the wait's cancellation to test protection from a
            // late result, not just a cooperative Files provider.
            try? await Task.sleep(for: .seconds(25))
            return try pack([lesson("Late synthetic preview", "Do not show this late preview.", level: "A2")])
        case 2:
            throw CocoaError(.fileReadNoPermission)
        default:
            return try pack([
                lesson("Synthetic garden lesson", "The flowers are ready.", level: "A2"),
                lesson("Synthetic parser lesson", "Please test the offline parser.", level: "B2")
            ])
        }
    }

    func saved() throws -> StudyDocumentSnapshot? {
        if let kept { return StudyDocumentSnapshot(pack: kept, revision: revision, done: []) }
        let original = try pack([lesson("Original synthetic practice", "The original draft stays here.", level: "A2")])
        kept = original
        return StudyDocumentSnapshot(pack: original, revision: revision, done: [])
    }

    func retain(_ pack: StudyPack, expected: UUID?) throws -> StudyDocumentSnapshot { throw StudyDocumentIssue.storage }
    func complete(_ id: String, expected: UUID) throws -> Set<String> { throw StudyDocumentIssue.storage }
    func remove(expected: UUID) throws { throw StudyDocumentIssue.storage }
    func isolate(expected damage: StudyIndexDamage) throws { throw StudyDocumentIssue.storage }

    private func lesson(_ title: String, _ text: String, level: String) -> [String: String] {
        ["title": title, "question": "What did you test?", "text": text, "tip": "Đọc chậm.",
         "phrase": "test", "meaning": "kiểm tra", "category": "Dev", "level": level]
    }

    private func pack(_ rows: [[String: String]]) throws -> StudyPack {
        let bytes = try JSONSerialization.data(withJSONObject: ["format": "speakly-study-1", "lessons": rows])
        // The adapter intentionally does not hide an uncooperative provider.
        return try StudyPack(data: bytes, checkCancellation: {})
    }
}
#endif
