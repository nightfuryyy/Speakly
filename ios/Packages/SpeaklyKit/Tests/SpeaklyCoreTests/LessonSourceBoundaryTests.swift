import Foundation
import SpeaklyCore
@testable import SpeaklyServices
import Testing

/// Mimics a transport that returns one last page even after cancellation.
private actor LateLessonPage: PublicCurriculumTransport {
    let bytes: Data
    private var continuation: CheckedContinuation<Void, Never>?
    private var released = false
    private(set) var calls = 0

    init(_ bytes: Data) { self.bytes = bytes }

    func page(kind: CurriculumKind, after: String?, timeout: TimeInterval) async throws -> Data {
        calls += 1
        if !released {
            await withCheckedContinuation { continuation = $0 }
        }
        return bytes
    }

    func release() {
        released = true
        continuation?.resume()
        continuation = nil
    }
}

@Test func publicLateTransportCannotPublishAfterCancelAndUnsupportedKindsNeverFetch() async throws {
    let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { url, _ in url.deletingLastPathComponent() }
    let bytes = try Data(contentsOf: root.appendingPathComponent("Generated/Learning/library.json"))
    let offline = try LearningCatalog.decode(bytes)
    let validPage = Data(#"""
    {"kind":"lesson","next":null,"skipped":0,"items":[{
      "id":"lesson:late","exercise":{"id":"late","title":"Late valid response","question":"What changed?",
      "text":"I changed it.","tip":"Đọc chậm.","phrase":"change","meaning":"thay đổi"}
    }]}
    """#.utf8)
    let unsupported = LateLessonPage(validPage)
    await unsupported.release()
    // A transport without the native pronunciation catalog cannot validate these slots.
    #expect(Set(CurriculumKind.allCases) == Set(CurriculumKind.loadable))
    for kind in CurriculumKind.pronunciation {
        await #expect(throws: PublicCurriculumError.unsupported) {
            _ = try await PublicCurriculum.read(kind, offline: offline, using: unsupported)
        }
    }
    let countBefore = await unsupported.calls
    #expect(countBefore == 0)
    let provider = LateLessonPage(validPage)
    let waiting = Task {
        try await PublicCurriculum.read(.lesson, offline: offline, using: provider)
    }
    for _ in 0..<200 {
        let attempts = await provider.calls
        if attempts == 1 { break }
        try await Task.sleep(for: .milliseconds(5))
    }
    let countInFlight = await provider.calls
    waiting.cancel()
    await provider.release()
    #expect(countInFlight == 1)
    await #expect(throws: CancellationError.self) { _ = try await waiting.value }
}

private struct RefusedStudyDocumentRead: StudyDocumentCoordinating {
    func read(_ url: URL, check: @Sendable () throws -> Void) throws -> Data {
        throw CocoaError(.fileReadNoPermission)
    }
    func cancel() {}
}

@Test func studyPermissionDenialDoesNotTouchConfirmedPackOrMakeItRepairable() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let denied = StudyDocumentReader(makeCoordinator: { RefusedStudyDocumentRead() })
    let store = LocalStudyDocuments(directory: folder, reader: denied)
    let original = try StudyPack(data: Data(#"""
    {"format":"speakly-study-1","lessons":[{"title":"Existing offline lesson","question":"What changed?",
      "text":"Nothing here changed.","tip":"Đọc chậm.","phrase":"changed","meaning":"thay đổi"}]}
    """#.utf8))
    let retained = try await store.retain(original, expected: nil)
    let done = try await store.complete(original.lessons[0].id, expected: retained.revision)
    let selection = folder.appendingPathComponent("permission-mock.json")
    do {
        _ = try await store.preview(file: selection)
        Issue.record("Expected a read permission error")
    } catch let error as CocoaError {
        #expect(error.code == .fileReadNoPermission)
    }
    let loaded = try await store.saved()
    #expect(loaded?.revision == retained.revision && loaded?.done == done)
    #expect(loaded?.pack.lessons.first?.text == "Nothing here changed.")
    #expect(loaded?.cleanupPending == false)
    #expect(!FileManager.default.fileExists(atPath: selection.path))
}
