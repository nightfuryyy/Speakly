import Foundation
import SpeaklyCore

// One opt-in private pack at a time. Keep a compact progress index separate
// so marking a lesson done never rewrites all MP3 data. App supplies its own
// Application Support directory. No learner data enters public catalog caches.
public actor LocalStudyDocuments: StudyDocumentStore {
    private struct Index: Codable {
        let schema: Int
        let revision: UUID
        let ids: Set<String>
        var done: Set<String>
    }
    private let folder: URL
    private var index: URL { folder.appendingPathComponent("index.json") }

    public init(directory: URL) {
        folder = directory.appendingPathComponent("PrivateStudy-v1", isDirectory: true)
    }

    private func archive(_ revision: UUID) -> URL {
        folder.appendingPathComponent(revision.uuidString + ".json")
    }

    public func preview(file: URL) throws -> StudyPack {
        guard file.isFileURL, file.host?.isEmpty != false, file.pathExtension.lowercased() == "json",
              file.query == nil, file.fragment == nil else { throw StudyDocumentIssue.unsupported }
        try Task.checkCancellation()
        #if canImport(Darwin)
        let scoped = file.startAccessingSecurityScopedResource()
        defer { if scoped { file.stopAccessingSecurityScopedResource() } }
        let coordinator = NSFileCoordinator(filePresenter: nil)
        var issue: NSError?
        var result: Result<Data, any Error>?
        coordinator.coordinate(readingItemAt: file, options: .withoutChanges, error: &issue) { selected in
            result = Result { try Self.read(selected, limit: StudyPack.limit) }
        }
        guard issue == nil, let result else { throw StudyDocumentIssue.storage }
        let bytes = try result.get()
        #else
        let bytes = try Self.read(file, limit: StudyPack.limit)
        #endif
        try Task.checkCancellation()
        return try StudyPack(data: bytes)
    }

    private static func read(_ file: URL, limit: Int) throws -> Data {
        let meta = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard meta.isRegularFile == true, meta.isSymbolicLink != true else { throw StudyDocumentIssue.unsupported }
        if let size = meta.fileSize, size > limit { throw StudyDocumentIssue.tooLarge }
        let input = try FileHandle(forReadingFrom: file)
        defer { try? input.close() }
        var data = Data()
        while true {
            try Task.checkCancellation()
            let room = limit - data.count
            guard let next = try input.read(upToCount: min(room + 1, 131_072)), !next.isEmpty else { break }
            guard next.count <= room else { throw StudyDocumentIssue.tooLarge }
            data.append(next)
        }
        guard meta.fileSize == nil || meta.fileSize == data.count else { throw StudyDocumentIssue.storage }
        return data
    }

    private func prepare() throws {
        var url = folder
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        #if canImport(Darwin)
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

    private func readIndex() throws -> Index? {
        let data: Data
        do { data = try Self.read(index, limit: 48 * 1_024) }
        catch CocoaError.fileReadNoSuchFile { return nil }
        catch CocoaError.fileNoSuchFile { return nil }
        let state = try JSONDecoder().decode(Index.self, from: data)
        guard state.schema == 1, (1...100).contains(state.ids.count), state.done.isSubset(of: state.ids) else {
            throw StudyDocumentIssue.storage
        }
        return state
    }

    /// Only recover a deletion already authorized for this exact revision.
    /// Never sweep recently staged archives, unrelated files or a live index.
    private func retire(_ revision: UUID) -> URL {
        folder.appendingPathComponent("removed-" + revision.uuidString + ".json")
    }

    private func finishRemovals(keeping active: UUID?) {
        let manager = FileManager.default
        guard let files = try? manager.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { return }
        for marker in files where marker.lastPathComponent.hasPrefix("removed-") {
            guard let id = UUID(uuidString: String(marker.deletingPathExtension().lastPathComponent.dropFirst(8))),
                  id != active, marker.lastPathComponent == retire(id).lastPathComponent,
                  let attributes = try? marker.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                  attributes.isRegularFile == true, attributes.isSymbolicLink != true,
                  let bytes = try? Self.read(marker, limit: 48 * 1_024),
                  let old = try? JSONDecoder().decode(Index.self, from: bytes),
                  old.revision == id, old.schema == 1 else { continue }
            let target = archive(id)
            if manager.fileExists(atPath: target.path) {
                guard let file = try? target.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                      file.isRegularFile == true, file.isSymbolicLink != true else { continue }
                do { try manager.removeItem(at: target) } catch { continue }
            }
            try? manager.removeItem(at: marker)
        }
    }

    public func saved() throws -> StudyDocumentSnapshot? {
        let current = try readIndex()
        finishRemovals(keeping: current?.revision)
        guard let state = current else { return nil }
        let pack = try StudyPack(data: Self.read(archive(state.revision), limit: StudyPack.limit))
        guard state.ids == pack.ids else { throw StudyDocumentIssue.storage }
        return StudyDocumentSnapshot(pack: pack, revision: state.revision, done: state.done)
    }

    public func retain(_ pack: StudyPack, expected: UUID?) throws -> StudyDocumentSnapshot {
        let prior = try readIndex()
        guard prior?.revision == expected else { throw StudyDocumentIssue.stale }
        let data = try pack.normalizedData()
        if let prior, prior.ids == pack.ids, try Self.read(archive(prior.revision), limit: StudyPack.limit) == data {
            return StudyDocumentSnapshot(pack: pack, revision: prior.revision, done: prior.done)
        }
        try prepare()
        let state = Index(schema: 1, revision: UUID(), ids: pack.ids, done: [])
        let target = archive(state.revision)
        try write(data, to: target)
        do {
            try Task.checkCancellation()
            guard try Self.read(target, limit: StudyPack.limit) == data else { throw StudyDocumentIssue.storage }
            try write(JSONEncoder().encode(state), to: index)
        } catch {
            try? FileManager.default.removeItem(at: target)
            throw error
        }
        if let prior { try? FileManager.default.removeItem(at: archive(prior.revision)) }
        return StudyDocumentSnapshot(pack: pack, revision: state.revision, done: [])
    }

    public func complete(_ id: String, expected: UUID) throws -> Set<String> {
        guard var state = try readIndex(), state.revision == expected, state.ids.contains(id) else {
            throw StudyDocumentIssue.stale
        }
        if state.done.insert(id).inserted { try write(JSONEncoder().encode(state), to: index) }
        return state.done
    }

    public func remove(expected: UUID) throws {
        guard let prior = try readIndex(), prior.revision == expected else { throw StudyDocumentIssue.stale }
        // Same-directory rename unpublishes the index first. A crash after
        // this exact point leaves a recoverable marker, never a dangling index.
        let marker = retire(prior.revision)
        try FileManager.default.moveItem(at: index, to: marker)
        finishRemovals(keeping: nil)
        if FileManager.default.fileExists(atPath: marker.path) { throw StudyDocumentIssue.storage }
    }
}
