import Dispatch
import Foundation
import SpeaklyCore
@testable import SpeaklyServices
import Testing

private func studyRows(_ labels: [String]) throws -> Data {
    let lessons = labels.map { label in
        ["title": label, "question": "How does it work?", "text": "I will review it.",
         "tip": "Đọc chậm.", "phrase": "review", "meaning": "xem xét"]
    }
    return try JSONSerialization.data(withJSONObject: ["format": "speakly-study-1", "lessons": lessons])
}

private func temporaryStudyFolder() throws -> URL {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    return dir
}

private enum StudyReadFixtureError: Error {
    case didNotEnter
    case releaseWatchdogExpired
    case slotDidNotReopen
}

/// Simulate a provider ignoring cancel() while it still holds a file handle.
/// No network, permissions or iCloud session. First read can unblock manually.
private final class DelayedStudyProvider: StudyDocumentCoordinating, @unchecked Sendable {
    private let lock = NSLock()
    private let release = DispatchSemaphore(value: 0)
    private let payload: Data
    private let retryPayload: Data
    private var reads = 0
    private var cancels = 0
    private var held = false
    private var entryResult: Bool?
    private var entryWaiter: CheckedContinuation<Bool, Never>?

    init(_ payload: Data, retryPayload: Data? = nil) {
        self.payload = payload
        self.retryPayload = retryPayload ?? payload
    }

    var isHeld: Bool { lock.withLock { held } }
    var cancelCount: Int { lock.withLock { cancels } }

    func cancel() { lock.withLock { cancels += 1 } }
    func unblock() { release.signal() }

    func read(_ url: URL, check: @Sendable () throws -> Void) throws -> Data {
        let first = lock.withLock {
            reads += 1
            if reads == 1 { held = true }
            return reads == 1
        }
        if first {
            signalEntry(true)
            defer { lock.withLock { held = false } }
            // The test, not a short timer, decides when I/O can finish.
            // If the test itself fails to release it, fail safely rather
            // than silently returning successful bytes from the watchdog.
            guard release.wait(timeout: .now() + .seconds(45)) == .success else {
                throw StudyReadFixtureError.releaseWatchdogExpired
            }
            // Deliberately ignore cancellation to exercise the reader gate.
            return payload
        }
        return retryPayload
    }

    /// Real worker entry wins exactly once. No repeated sleep or inference
    /// from the time the test task happens to be rescheduled.
    private func signalEntry(_ didEnter: Bool) {
        let waiter = lock.withLock { () -> CheckedContinuation<Bool, Never>? in
            guard entryResult == nil else { return nil }
            entryResult = didEnter
            defer { entryWaiter = nil }
            return entryWaiter
        }
        waiter?.resume(returning: didEnter)
    }

    func waitForEntry() async throws {
        let didEnter = await withCheckedContinuation { (waiter: CheckedContinuation<Bool, Never>) in
            let completed = lock.withLock { () -> Bool? in
                if let entryResult { return entryResult }
                guard entryWaiter == nil else { return false }
                entryWaiter = waiter
                return nil
            }
            if let completed {
                waiter.resume(returning: completed)
            } else {
                // Fail a never-started fixture without using a blocked
                // thread or the production reader's cancellation timer.
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + .seconds(30)) { [self] in
                    signalEntry(false)
                }
            }
        }
        guard didEnter else { throw StudyReadFixtureError.didNotEnter }
    }
}

/// After explicit release, wait for the coordinator to surrender the slot.
/// Any error other than the known, transient busy state is still a failure.
private func previewAfterWorkerRelease(_ store: LocalStudyDocuments, file: URL) async throws -> StudyPack {
    let limit = ContinuousClock.now.advanced(by: .seconds(20))
    repeat {
        do { return try await store.preview(file: file) }
        catch StudyDocumentIssue.busy { try await Task.sleep(for: .milliseconds(10)) }
    } while ContinuousClock.now < limit
    throw StudyReadFixtureError.slotDidNotReopen
}

@Test func studyCancelsAStalledProviderWithoutBlockingTheLocalStore() async throws {
    let folder = try temporaryStudyFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let provider = DelayedStudyProvider(try studyRows(["Late preview"]))
    defer { provider.unblock() }
    // This case tests explicit cancellation, not an expiring deadline.
    let reader = StudyDocumentReader(timeoutMS: 60_000, makeCoordinator: { provider })
    let store = LocalStudyDocuments(directory: folder, reader: reader)
    let fake = folder.appendingPathComponent("selection.json")
    let existing = try StudyPack(data: studyRows(["Already saved"]))
    let original = try await store.retain(existing, expected: nil)
    let work = Task.detached(priority: .userInitiated) { try await store.preview(file: fake) }
    defer { work.cancel() }
    try await provider.waitForEntry()
    let marked = try await store.complete(existing.lessons[0].id, expected: original.revision)
    #expect(marked == existing.ids && provider.isHeld)
    work.cancel()
    await #expect(throws: CancellationError.self) { _ = try await work.value }
    #expect(provider.cancelCount == 1)
    #expect(provider.isHeld)
    await #expect(throws: StudyDocumentIssue.busy) { _ = try await store.preview(file: fake) }
    provider.unblock()
    // The slot is reusable only after the underlying work actually leaves.
    let next = try await previewAfterWorkerRelease(store, file: fake)
    #expect(next.lessons.first?.title == "Late preview")
    let retained = try await store.saved()
    #expect(retained?.revision == original.revision && retained?.done == marked)
}

@Test func studyDeadlineCompletesWithoutWaitingForProviderAndDoesNotPublish() async throws {
    let folder = try temporaryStudyFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let provider = DelayedStudyProvider(try studyRows(["Never publish"]),
                                        retryPayload: try studyRows(["Fresh preview"]))
    defer { provider.unblock() }
    // Keep a real, short deadline with enough room for a cold runner to
    // start the worker. The 45 s emergency release is not the API deadline.
    let reader = StudyDocumentReader(timeoutMS: 8_000, makeCoordinator: { provider })
    let store = LocalStudyDocuments(directory: folder, reader: reader)
    let file = folder.appendingPathComponent("selection.json")
    let work = Task.detached(priority: .userInitiated) { try await store.preview(file: file) }
    defer { work.cancel() }
    try await provider.waitForEntry()
    await #expect(throws: StudyDocumentIssue.timedOut) { _ = try await work.value }
    #expect(provider.cancelCount == 1 && provider.isHeld)
    #expect(try await store.saved() == nil)
    await #expect(throws: StudyDocumentIssue.busy) { _ = try await store.preview(file: file) }
    provider.unblock()
    let fresh = try await previewAfterWorkerRelease(store, file: file)
    #expect(fresh.lessons.first?.title == "Fresh preview")
    #expect(try await store.saved() == nil)
}

@Test func studyPreviewKeepsOriginalAndRejectsSymbolicOrOversizedInput() async throws {
    let folder = try temporaryStudyFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let original = folder.appendingPathComponent("original.json")
    let alias = folder.appendingPathComponent("alias.json")
    let huge = folder.appendingPathComponent("huge.json")
    let data = try studyRows(["Private original"])
    try data.write(to: original)
    try FileManager.default.createSymbolicLink(at: alias, withDestinationURL: original)
    try Data().write(to: huge)
    let output = try FileHandle(forWritingTo: huge)
    try output.truncate(atOffset: UInt64(StudyPack.limit + 1))
    try output.close()
    let store = LocalStudyDocuments(directory: folder, reader: StudyDocumentReader())
    await #expect(throws: StudyDocumentIssue.unsupported) { _ = try await store.preview(file: alias) }
    await #expect(throws: StudyDocumentIssue.tooLarge) { _ = try await store.preview(file: huge) }
    #expect(try Data(contentsOf: original) == data)
    #expect(try await store.saved() == nil)
}

private func journal(_ directory: URL, revision: UUID, replaces: UUID) throws -> URL {
    let url = directory.appendingPathComponent("pending-" + revision.uuidString + ".json")
    let metadata: [String: Any] = ["schema": 1, "revision": revision.uuidString, "replaced": replaces.uuidString]
    try JSONSerialization.data(withJSONObject: metadata).write(to: url)
    return url
}

@Test func studyStartupOnlyRemovesOwnedOrphansBeforeAndAfterIndexPublication() async throws {
    let folder = try temporaryStudyFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = LocalStudyDocuments(directory: folder)
    let bytes = try studyRows(["Live pack"])
    let pack = try StudyPack(data: bytes)
    let first = try await store.retain(pack, expected: nil)
    let privateFolder = folder.appendingPathComponent("PrivateStudy-v1")
    let original = folder.appendingPathComponent("source.json")
    let unrelated = privateFolder.appendingPathComponent(UUID().uuidString + ".json")
    try bytes.write(to: original)
    try bytes.write(to: unrelated)

    let staged = UUID()
    let stagedCopy = privateFolder.appendingPathComponent(staged.uuidString + ".json")
    let beforeCommit = try journal(privateFolder, revision: staged, replaces: first.revision)
    try pack.normalizedData().write(to: stagedCopy)
    #expect(try await LocalStudyDocuments(directory: folder).saved()?.revision == first.revision)
    #expect(!FileManager.default.fileExists(atPath: stagedCopy.path))
    #expect(!FileManager.default.fileExists(atPath: beforeCommit.path))

    let replacement = try StudyPack(data: studyRows(["Replacement"]))
    let second = try await store.retain(replacement, expected: first.revision)
    let hiddenCopy = privateFolder.appendingPathComponent(first.revision.uuidString + ".json")
    try pack.normalizedData().write(to: hiddenCopy)
    let afterCommit = try journal(privateFolder, revision: second.revision, replaces: first.revision)
    #expect(try await LocalStudyDocuments(directory: folder).saved()?.revision == second.revision)
    #expect(!FileManager.default.fileExists(atPath: hiddenCopy.path))
    #expect(!FileManager.default.fileExists(atPath: afterCommit.path))
    let originalBytes = try Data(contentsOf: original)
    let unrelatedBytes = try Data(contentsOf: unrelated)
    #expect(originalBytes == bytes && unrelatedBytes == bytes)
}

@Test func studyCleanupDoesNotGuessWhenIndexIsUnreadableOrFollowAnArchiveLink() async throws {
    let folder = try temporaryStudyFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let bytes = try studyRows(["Protected"])
    let original = folder.appendingPathComponent("source.json")
    try bytes.write(to: original)
    let store = LocalStudyDocuments(directory: folder)
    let pack = try StudyPack(data: bytes)
    let state = try await store.retain(pack, expected: nil)
    let root = folder.appendingPathComponent("PrivateStudy-v1")
    let active = root.appendingPathComponent(state.revision.uuidString + ".json")
    let index = root.appendingPathComponent("index.json")
    let good = try Data(contentsOf: index)
    let staged = UUID()
    let artifact = root.appendingPathComponent(staged.uuidString + ".json")
    let pending = try journal(root, revision: staged, replaces: state.revision)
    try good.write(to: artifact)
    try Data("malformed index".utf8).write(to: index)
    await #expect(throws: DecodingError.self) { _ = try await store.saved() }
    #expect(FileManager.default.fileExists(atPath: active.path))
    #expect(FileManager.default.fileExists(atPath: artifact.path))
    #expect(FileManager.default.fileExists(atPath: pending.path))
    try good.write(to: index)
    #expect(try await store.saved()?.revision == state.revision)
    #expect(!FileManager.default.fileExists(atPath: artifact.path))

    try FileManager.default.removeItem(at: active)
    try FileManager.default.createSymbolicLink(at: active, withDestinationURL: original)
    await #expect(throws: StudyDocumentIssue.cleanupPending) { try await store.remove(expected: state.revision) }
    #expect(!FileManager.default.fileExists(atPath: index.path))
    let marker = root.appendingPathComponent("removed-" + state.revision.uuidString + ".json")
    #expect(FileManager.default.fileExists(atPath: marker.path))
    #expect(try FileManager.default.destinationOfSymbolicLink(atPath: active.path) == original.path)
    #expect(try Data(contentsOf: original) == bytes)
    await #expect(throws: StudyDocumentIssue.cleanupPending) { _ = try await store.saved() }
    try FileManager.default.removeItem(at: active)
    #expect(try await store.saved() == nil)
    #expect(!FileManager.default.fileExists(atPath: marker.path))
    #expect(try Data(contentsOf: original) == bytes)
}

@Test func studyPreindexSearchPreservesStableOrderingAndAllSixFieldsAtCapacity() async throws {
    let sampleFields = ["title", "source", "question", "text", "phrase", "meaning"]
    let filler = String(repeating: " lặp", count: 425)
    let rows = (0..<100).map { i in
        var row = Dictionary(uniqueKeysWithValues: sampleFields.enumerated().map { j, name in
            (name, "Đồng đội giá trị \(i)-\(j)-end" + filler)
        })
        row["tip"] = "Nghe rõ các âm cuối."
        row["level"] = i % 2 == 0 ? "B1" : "B2"
        row["category"] = i % 2 == 0 ? "Dev" : "Phỏng vấn"
        if i == 99 {
            row["audio"] = "data:audio/mpeg;base64," + Data("ID3syntheticHeader".utf8).base64EncodedString()
        }
        return row
    }
    let data = try JSONSerialization.data(withJSONObject: ["format": "speakly-study-1", "lessons": rows])
    let pack = try StudyPack(data: data)
    #expect(pack.lessons.count == 100 && pack.ids.count == 100 && pack.audioCount == 1)
    #expect(pack.categories == ["Dev", "Phỏng vấn"])
    var filters = StudyFilters()
    for col in sampleFields.indices {
        filters.query = "  DONG DOI GIA TRI 99-\(col)-end  "
        let results = try await pack.search(filters, done: [], debounce: .zero)
        #expect(results.map(\.id) == [pack.lessons[99].id])
    }
    filters.query = "dong doi"
    filters.type = .text
    filters.category = "Dev"
    filters.level = "B1"
    filters.unfinished = true
    let finished = Set([pack.lessons[0].id])
    let filtered = try await pack.search(filters, done: finished, debounce: .zero)
    let expectedLessonIDs = stride(from: 2, to: 100, by: 2).map { pack.lessons[$0].id }
    let filteredIDs = filtered.map(\.id)
    #expect(filteredIDs == expectedLessonIDs)
    #expect(StudyFilters.limitedQuery(String(repeating: "🙂", count: 241)).utf16.count == 240)
    let oldFilters = filters
    let oldQuery = Task { try await pack.search(oldFilters, done: finished, debounce: .seconds(10)) }
    oldQuery.cancel()
    await #expect(throws: CancellationError.self) { _ = try await oldQuery.value }
    let replacement = try await pack.search(StudyFilters(), done: [], debounce: .zero)
    #expect(replacement.map(\.id) == pack.lessons.map(\.id))
}

#if canImport(CryptoKit)
private func damagedProof(_ store: LocalStudyDocuments) async throws -> StudyIndexDamage {
    do { _ = try await store.saved() }
    catch StudyDocumentIssue.damagedIndex(let damage) { return damage }
    Issue.record("Expected a confirmed damaged-index proof")
    throw StudyDocumentIssue.storage
}

@Test func studyConfirmedIsolationPreservesExactOldBytesAndLetsTheUserStartFresh() async throws {
    let folder = try temporaryStudyFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let bytes = try studyRows(["Existing copy"])
    let source = folder.appendingPathComponent("source.json")
    try bytes.write(to: source)
    let store = LocalStudyDocuments(directory: folder)
    let preserved = try await store.retain(StudyPack(data: bytes), expected: nil)
    let root = folder.appendingPathComponent("PrivateStudy-v1")
    let index = root.appendingPathComponent("index.json")
    let archive = root.appendingPathComponent(preserved.revision.uuidString + ".json")
    let archivedBytes = try Data(contentsOf: archive)
    let stage = UUID()
    let pending = try journal(root, revision: stage, replaces: preserved.revision)
    let unresolved = root.appendingPathComponent(stage.uuidString + ".json")
    try archivedBytes.write(to: unresolved)

    let damaged = Data("{\"schema\":1,\"revision\":".utf8)
    try damaged.write(to: index)
    let proof = try await damagedProof(store)
    // Merely reading the broken index doesn't move or remove anything.
    #expect(try Data(contentsOf: index) == damaged)
    try await store.isolate(expected: proof)
    #expect(!FileManager.default.fileExists(atPath: index.path))
    let isolated = root.appendingPathComponent("index-isolated-v1.json")
    #expect(try Data(contentsOf: isolated) == damaged)
    #expect(try await store.saved() == nil)
    // The abandoned generation's pending cleanup is not reinterpreted as
    // proof that every old archive was inactive.
    #expect(FileManager.default.fileExists(atPath: pending.path))
    #expect(try Data(contentsOf: archive) == archivedBytes)
    #expect(try Data(contentsOf: unresolved) == archivedBytes)

    let fresh = try StudyPack(data: studyRows(["New file"]))
    let saved = try await store.retain(fresh, expected: nil)
    #expect(try await LocalStudyDocuments(directory: folder).saved()?.revision == saved.revision)
    await #expect(throws: StudyDocumentIssue.stale) { try await store.isolate(expected: proof) }
    try await store.remove(expected: saved.revision)
    #expect(try await store.saved() == nil)
    #expect(try Data(contentsOf: isolated) == damaged)
    #expect(try Data(contentsOf: archive) == archivedBytes)
    #expect(try Data(contentsOf: source) == bytes)
}

@Test func studyIsolationRechecksProofAndNeverOffersItForForeignFilesOrReadFailures() async throws {
    let folder = try temporaryStudyFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = LocalStudyDocuments(directory: folder)
    let first = try StudyPack(data: studyRows(["Known version"]))
    let saved = try await store.retain(first, expected: nil)
    let root = folder.appendingPathComponent("PrivateStudy-v1")
    let index = root.appendingPathComponent("index.json")
    let healthy = try Data(contentsOf: index)
    let broken = Data("{\"schema\":1,\"revision\":".utf8)
    try broken.write(to: index)
    let proof = try await damagedProof(store)
    let different = Data("{\"schema\":1,\"revision\":\"changed".utf8)
    try different.write(to: index)
    await #expect(throws: StudyDocumentIssue.stale) { try await store.isolate(expected: proof) }
    #expect(try Data(contentsOf: index) == different)

    let active = try JSONSerialization.jsonObject(with: healthy)
    var future = try #require(active as? [String: Any])
    future["schema"] = 2
    let unknownFiles = [try JSONSerialization.data(withJSONObject: future),
                        Data(#"{"kind":"another-file","schema":1}"#.utf8)]
    for unknown in unknownFiles {
        try unknown.write(to: index)
        do { _ = try await store.saved(); Issue.record("Unrecognized index was accepted") }
        catch StudyDocumentIssue.damagedIndex(_) { Issue.record("Unrecognized index was offered for isolation") }
        catch {}
        #expect(try Data(contentsOf: index) == unknown)
    }

    // A directory at the index path mimics an inaccessible/non-regular
    // resource. The stale proof does not permit writes or a move.
    try FileManager.default.removeItem(at: index)
    try FileManager.default.createDirectory(at: index, withIntermediateDirectories: false)
    await #expect(throws: StudyDocumentIssue.storage) { _ = try await store.saved() }
    await #expect(throws: StudyDocumentIssue.storage) { try await store.isolate(expected: proof) }
    try FileManager.default.removeItem(at: index)
    try healthy.write(to: index)
    await #expect(throws: StudyDocumentIssue.stale) { try await store.isolate(expected: proof) }
    #expect(try await store.saved()?.revision == saved.revision)
    #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("index-isolated-v1.json").path))
}
#endif
