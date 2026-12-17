import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif
import SpeaklyCore

/// The Files reader never occupies the local disk actor. Every operation
/// receives a device-only directory, not a source URL from the picker.
public struct LocalStudyDocuments: StudyDocumentStore {
    private let disk: PrivateStudyFiles
    private let reader: StudyDocumentReader

    public init(directory: URL) {
        self.init(directory: directory, reader: .shared)
    }

    init(directory: URL, reader: StudyDocumentReader) {
        self.disk = PrivateStudyFiles(folder: directory.appendingPathComponent("PrivateStudy-v1", isDirectory: true))
        self.reader = reader
    }

    public func preview(file: URL) async throws -> StudyPack { try await reader.preview(file) }

    public func saved() async throws -> StudyDocumentSnapshot? {
        try await PrivateStudyDisk.shared.run { try disk.current().saved() }
    }

    public func retain(_ pack: StudyPack, expected: UUID?) async throws -> StudyDocumentSnapshot {
        try await PrivateStudyDisk.shared.run { try disk.current().retain(pack, expected: expected) }
    }

    public func complete(_ id: String, expected: UUID) async throws -> Set<String> {
        try await PrivateStudyDisk.shared.run { try disk.current().complete(id, expected: expected) }
    }

    public func remove(expected: UUID) async throws {
        try await PrivateStudyDisk.shared.run { try disk.current().remove(expected: expected) }
    }

    public func isolate(expected damage: StudyIndexDamage) async throws {
        try await PrivateStudyDisk.shared.run { try disk.current().isolate(expected: damage) }
    }
}

/// Multiple screen/store instances can address the same folder. Serialize
/// their index checks, commits and recovery; never suspend a transaction.
private actor PrivateStudyDisk {
    static let shared = PrivateStudyDisk()
    func run<T: Sendable>(_ operation: @Sendable () throws -> T) rethrows -> T {
        try operation()
    }
}

private struct PrivateStudyFiles: Sendable {
    private struct Index: Codable {
        let schema: Int
        let revision: UUID
        let ids: Set<String>
        var done: Set<String>

        var valid: Bool {
            schema == 1 && (1...100).contains(ids.count) && done.isSubset(of: ids)
        }
    }

    /// Created before any new archive. References only revision IDs, never a
    /// file-picker URL. Authorizes startup cleanup of stage and previous copy
    /// once they are no longer the active index revision.
    private struct Pending: Codable {
        let schema: Int
        let revision: UUID
        let replaced: UUID?
        var valid: Bool { schema == 1 && revision != replaced }
    }

    let folder: URL
    private let generation: Int
    private static let maxIsolations = 4
    private var manager: FileManager { .default }
    private var index: URL { folder.appendingPathComponent("index.json", isDirectory: false) }
    private var isolatedIndex: URL { folder.appendingPathComponent("index-isolated-v1.json", isDirectory: false) }
    private var freshStore: URL { folder.appendingPathComponent("FreshStudy-v1", isDirectory: true) }

    init(folder: URL, generation: Int = 0) {
        self.folder = folder
        self.generation = generation
    }

    /// A one-file rename freezes the old generation, including its cleanup
    /// journals. They are never swept with a guessed nil active revision.
    /// No archive, file-picker original or unknown item is moved or deleted.
    func current() throws -> Self {
        var store = self
        for _ in 0...Self.maxIsolations {
            guard let folderType = try type(store.folder) else { return store }
            guard folderType == .typeDirectory else { throw StudyDocumentIssue.storage }
            guard let markerType = try type(store.isolatedIndex) else { return store }
            guard markerType == .typeRegular, try type(store.index) == nil,
                  store.generation < Self.maxIsolations else { throw StudyDocumentIssue.storage }
            store = Self(folder: store.freshStore, generation: store.generation + 1)
        }
        throw StudyDocumentIssue.storage
    }

    private func archive(_ revision: UUID) -> URL {
        folder.appendingPathComponent(revision.uuidString + ".json", isDirectory: false)
    }

    private func pending(_ revision: UUID) -> URL {
        folder.appendingPathComponent("pending-" + revision.uuidString + ".json", isDirectory: false)
    }

    private func retire(_ revision: UUID) -> URL {
        folder.appendingPathComponent("removed-" + revision.uuidString + ".json", isDirectory: false)
    }

    /// Query the inode itself, not its destination. Refuse to traverse a link
    /// masquerading as the private store, marker, archive or index.
    private func type(_ url: URL) throws -> FileAttributeType? {
        do {
            let attributes = try manager.attributesOfItem(atPath: url.path)
            guard let type = attributes[.type] as? FileAttributeType else { throw StudyDocumentIssue.storage }
            return type
        } catch CocoaError.fileNoSuchFile { return nil }
        catch CocoaError.fileReadNoSuchFile { return nil }
    }

    private func prepare() throws {
        let before = try type(folder)
        if before == nil { try manager.createDirectory(at: folder, withIntermediateDirectories: true) }
        guard try type(folder) == .typeDirectory else { throw StudyDocumentIssue.storage }
        #if canImport(Darwin)
        var url = folder
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try url.setResourceValues(flags)
        #endif
    }

    private func write(_ data: Data, to file: URL) throws {
        #if os(iOS)
        try data.write(to: file, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: file, options: .atomic)
        #endif
    }

    private func read(_ file: URL, limit: Int) throws -> Data {
        try StudyDocumentBytes.read(file, limit: limit) { try Task.checkCancellation() }
    }

    private func readIndex(check: () throws -> Void = { try Task.checkCancellation() }) throws -> Index? {
        guard let folderType = try type(folder) else { return nil }
        guard folderType == .typeDirectory else { throw StudyDocumentIssue.storage }
        guard let indexType = try type(index) else { return nil }
        guard indexType == .typeRegular else { throw StudyDocumentIssue.storage }
        let size = try index.resourceValues(forKeys: [.fileSizeKey]).fileSize
        let bytes = try StudyDocumentBytes.read(index, limit: 48 * 1_024, check: check)
        guard size == bytes.count else { throw StudyDocumentIssue.storage }
        try check()
        let state: Index
        do { state = try JSONDecoder().decode(Index.self, from: bytes) }
        catch let parsing as DecodingError {
            if recognizableBrokenIndex(bytes), let damage = proof(bytes) {
                throw StudyDocumentIssue.damagedIndex(damage)
            }
            throw parsing
        }
        // A future version is not broken. Do not offer to set it aside.
        guard state.schema == 1 else { throw StudyDocumentIssue.storage }
        guard state.valid else {
            if let damage = proof(bytes) { throw StudyDocumentIssue.damagedIndex(damage) }
            throw StudyDocumentIssue.storage
        }
        return state
    }

    private func proof(_ bytes: Data) -> StudyIndexDamage? {
        guard generation < Self.maxIsolations else { return nil }
        #if canImport(CryptoKit)
        var digest = SHA256()
        digest.update(data: Data(index.standardizedFileURL.path.utf8))
        digest.update(data: Data([0]))
        digest.update(data: bytes)
        return StudyIndexDamage(proof: Data(digest.finalize()))
        #else
        return nil
        #endif
    }

    private func recognizableBrokenIndex(_ bytes: Data) -> Bool {
        // Fully read zero-byte reserved index or recognizable v1 metadata.
        // Do not classify file providers/errors or arbitrary JSON as corruption.
        if bytes.isEmpty { return true }
        let keys: Set<String> = ["schema", "revision", "ids", "done"]
        if let record = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any] {
            guard Set(record.keys).isSubset(of: keys) else { return false }
            if let schema = record["schema"] as? Int { return schema == 1 }
            return record["schema"] == nil && record["revision"] != nil && record["ids"] != nil
        }
        guard let text = String(data: bytes, encoding: .utf8) else { return false }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.range(of: #""schema"\s*:"#, options: .regularExpression) != nil &&
            trimmed.range(of: #""schema"\s*:\s*1(?=\s*[},]|\s*$)"#, options: .regularExpression) == nil { return false }
        return trimmed.range(of: #"^\{\s*"(schema|revision|ids|done)"\s*:"#,
                             options: .regularExpression) != nil
    }

    func isolate(expected proof: StudyIndexDamage) throws {
        try Task.checkCancellation()
        let observed: StudyIndexDamage
        do {
            _ = try readIndex()
            throw StudyDocumentIssue.stale
        } catch StudyDocumentIssue.damagedIndex(let damage) {
            observed = damage
        }
        guard observed == proof else { throw StudyDocumentIssue.stale }
        guard try type(isolatedIndex) == nil, try type(freshStore) == nil else {
            throw StudyDocumentIssue.storage
        }
        try Task.checkCancellation()
        try manager.moveItem(at: index, to: isolatedIndex)
    }

    /// Never remove an unrecognized filename, symlink, directory or any path
    /// outside our app-owned folder. Require verified absence, not just a failed lookup.
    private func unlinkRegular(_ url: URL) -> Bool {
        do {
            guard let target = try type(url) else { return true }
            guard target == .typeRegular, OwnedFile.unlinkRegular(url) else { return false }
            return try type(url) == nil
        } catch { return false }
    }

    private func markerData(_ url: URL) throws -> Data {
        // Once a confirmed commit/delete starts its cleanup, allow it to
        // finish even if the waiting screen disappears.
        guard try type(url) == .typeRegular else { throw StudyDocumentIssue.storage }
        return try StudyDocumentBytes.read(url, limit: 48 * 1_024, check: {})
    }

    private func finishRemovals(keeping active: UUID?) -> Bool {
        do {
            guard let folderType = try type(folder) else { return true }
            guard folderType == .typeDirectory else { return false }
            let files = try manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            var clean = true
            for url in files {
                let filename = url.lastPathComponent
                let isDelete = filename.hasPrefix("removed-")
                guard isDelete || filename.hasPrefix("pending-"),
                      let id = UUID(uuidString: String(url.deletingPathExtension().lastPathComponent.dropFirst(8))),
                      filename == (isDelete ? retire(id) : pending(id)).lastPathComponent else { continue }
                guard let bytes = try? markerData(url) else { clean = false; continue }
                if isDelete {
                    guard let old = try? JSONDecoder().decode(Index.self, from: bytes),
                          old.valid, old.revision == id, id != active else { clean = false; continue }
                    if !unlinkRegular(archive(id)) || !unlinkRegular(url) { clean = false }
                } else {
                    guard let staged = try? JSONDecoder().decode(Pending.self, from: bytes),
                          staged.valid, staged.revision == id else { clean = false; continue }
                    let stageRemoved = id == active || unlinkRegular(archive(id))
                    let priorRemoved = staged.replaced.map { $0 == active || unlinkRegular(archive($0)) } ?? true
                    if !stageRemoved || !priorRemoved || !unlinkRegular(url) { clean = false }
                }
            }
            return clean
        } catch { return false }
    }

    func saved() throws -> StudyDocumentSnapshot? {
        try Task.checkCancellation()
        // If the index is unreadable, do not guess that a pack is inactive.
        let current = try readIndex()
        let cleanupPending = !finishRemovals(keeping: current?.revision)
        guard let current else {
            if cleanupPending { throw StudyDocumentIssue.cleanupPending }
            return nil
        }
        let pack = try StudyPack(data: read(archive(current.revision), limit: StudyPack.limit))
        guard current.ids == pack.ids else { throw StudyDocumentIssue.storage }
        return StudyDocumentSnapshot(pack: pack, revision: current.revision, done: current.done,
                                     cleanupPending: cleanupPending)
    }

    func retain(_ pack: StudyPack, expected: UUID?) throws -> StudyDocumentSnapshot {
        try Task.checkCancellation()
        let prior = try readIndex()
        guard prior?.revision == expected else { throw StudyDocumentIssue.stale }
        let data = try pack.normalizedData()
        let clean = finishRemovals(keeping: prior?.revision)
        if let prior, prior.ids == pack.ids, try read(archive(prior.revision), limit: StudyPack.limit) == data {
            return StudyDocumentSnapshot(pack: pack, revision: prior.revision, done: prior.done,
                                         cleanupPending: !clean)
        }
        guard clean else { throw StudyDocumentIssue.cleanupPending }
        try Task.checkCancellation()
        try prepare()
        let state = Index(schema: 1, revision: UUID(), ids: pack.ids, done: [])
        let stage = Pending(schema: 1, revision: state.revision, replaced: prior?.revision)
        let target = archive(state.revision)
        try write(JSONEncoder().encode(stage), to: pending(state.revision))
        do {
            try write(data, to: target)
            guard try read(target, limit: StudyPack.limit) == data else { throw StudyDocumentIssue.storage }
            try Task.checkCancellation()
            try write(JSONEncoder().encode(state), to: index)
        } catch {
            // If publication had an ambiguous I/O failure, recover against
            // the current index rather than risk removing a live archive.
            let written = Result { try readIndex(check: {}) }
            if case .success(let active) = written { _ = finishRemovals(keeping: active?.revision) }
            throw error
        }
        let cleanupPending = !finishRemovals(keeping: state.revision)
        return StudyDocumentSnapshot(pack: pack, revision: state.revision, done: [], cleanupPending: cleanupPending)
    }

    func complete(_ id: String, expected: UUID) throws -> Set<String> {
        try Task.checkCancellation()
        guard var state = try readIndex(), state.revision == expected, state.ids.contains(id) else {
            throw StudyDocumentIssue.stale
        }
        if state.done.insert(id).inserted { try write(JSONEncoder().encode(state), to: index) }
        return state.done
    }

    func remove(expected: UUID) throws {
        try Task.checkCancellation()
        guard let prior = try readIndex(), prior.revision == expected else { throw StudyDocumentIssue.stale }
        // Index first: rename in the same directory, then delete only the
        // confirmed app copy. The same marker is recovered on next open.
        let marker = retire(prior.revision)
        try manager.moveItem(at: index, to: marker)
        guard finishRemovals(keeping: nil) else { throw StudyDocumentIssue.cleanupPending }
        do {
            guard try type(marker) == nil, try type(archive(prior.revision)) == nil else {
                throw StudyDocumentIssue.cleanupPending
            }
        } catch { throw StudyDocumentIssue.cleanupPending }
    }
}
