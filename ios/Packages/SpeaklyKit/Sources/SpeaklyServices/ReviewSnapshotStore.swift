import Foundation
import SpeaklyCore
#if canImport(CryptoKit)
import CryptoKit
#endif

public struct ReviewSnapshot: Sendable, Equatable {
    public let revision: UUID?
    public let study: WebStudyBackup
    public let recoveredPrevious: Bool
    /// The manifest's current generation, which can differ from the loaded fallback.
    let activeGeneration: UUID?
}

/// One instance per local library, injected by the app. The private directory holds
/// immutable generations; only the manifest is replaced. No live prefs, Keychain,
/// media, speech session, or cloud state are part of these study snapshots.
public actor ReviewSnapshotStore {
    private struct Manifest: Codable {
        let version: Int
        let current: UUID
        let previous: UUID?
    }

    #if canImport(CryptoKit)
    // Reread the protected file and verify its contents before reusing a decoded generation.
    private var cache: (id: UUID, digest: SHA256.Digest, study: WebStudyBackup)?
    #endif

    private let directory: URL
    private var manifestURL: URL { directory.appendingPathComponent("index.json") }
    private let checkpoint: @Sendable (Checkpoint) throws -> Void

    public init(directory: URL) {
        self.directory = directory.appendingPathComponent("SpeaklyReview-v1", isDirectory: true)
        self.checkpoint = { _ in }
    }

    enum Checkpoint: Sendable { case staged, beforePublication, afterPublication }
    init(directory: URL, checkpoint: @escaping @Sendable (Checkpoint) throws -> Void) {
        self.directory = directory.appendingPathComponent("SpeaklyReview-v1", isDirectory: true)
        self.checkpoint = checkpoint
    }

    private func file(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString + ".json")
    }

    private func load(_ id: UUID, activeGeneration: UUID, fallback: Bool) throws -> ReviewSnapshot {
        let url = file(id)
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
        guard let size, size <= WebStudyBackup.maximumBytes else { throw ReviewDataError.fileTooLarge }
        let bytes = try Data(contentsOf: url)
        guard bytes.count <= WebStudyBackup.maximumBytes else { throw ReviewDataError.fileTooLarge }
        #if canImport(CryptoKit)
        let digest = SHA256.hash(data: bytes)
        if let cache, cache.id == id, cache.digest == digest {
            return ReviewSnapshot(revision: id, study: cache.study, recoveredPrevious: fallback,
                                  activeGeneration: activeGeneration)
        }
        #endif
        let study = try WebStudyBackup.read(bytes, includeProfile: true)
        guard study.skippedGroupCount == 0 else { throw ReviewDataError.unreadableSnapshot }
        #if canImport(CryptoKit)
        cache = (id, digest, study)
        #endif
        return ReviewSnapshot(revision: id, study: study, recoveredPrevious: fallback,
                              activeGeneration: activeGeneration)
    }

    public func read() throws -> ReviewSnapshot {
        let raw: Data
        do {
            raw = try Data(contentsOf: manifestURL)
        } catch CocoaError.fileReadNoSuchFile {
            return ReviewSnapshot(revision: nil, study: WebStudyBackup(), recoveredPrevious: false,
                                  activeGeneration: nil)
        }
        let manifest = try JSONDecoder().decode(Manifest.self, from: raw)
        guard manifest.version == 1 else { throw ReviewDataError.unsupportedVersion }
        do {
            return try load(manifest.current, activeGeneration: manifest.current, fallback: false)
        } catch let error as CocoaError where error.code == .fileReadNoPermission {
            // Data protection right after the device locks, or a permission problem: the newer
            // generation is unreadable for now, not corrupt. Never offer the older copy for it.
            throw error
        } catch {
            guard let previous = manifest.previous else { throw error }
            return try load(previous, activeGeneration: manifest.current, fallback: true)
        }
    }

    /// Routine saves must not publish an older snapshot over an unreadable newer
    /// generation, even if the fallback's revision matches the caller's value.
    @discardableResult
    public func commit(_ next: WebStudyBackup, replacing expected: UUID?) throws -> ReviewSnapshot {
        try publish(next, replacing: expected, intent: .edit)
    }

    /// Other features may have just graded a card or saved its bookmark. Merge
    /// against the current snapshot atomically, but never replay stale shelf
    /// state over a confirmed restore or a recovered generation.
    func updateLearning(_ changes: WebStudyBackup, expecting expected: WebStudyBackup) throws -> WebStudyBackup {
        let latest = try read()
        guard !latest.recoveredPrevious else { throw ReviewDataError.recoveryRequired }
        let current = latest.study.selecting(LearningBackup.groups)
        guard current == expected else { throw ReviewDataError.staleRevision }
        let selected = changes.selecting(LearningBackup.groups)
        guard !selected.includedGroups.isEmpty else { return current }
        let committed = try commit(latest.study.applying(selected), replacing: latest.revision)
        return committed.study.selecting(LearningBackup.groups)
    }

    /// Call after the user confirms a transfer preview. Only an explicit study
    /// backup restore can replace a recovered snapshot; merging cards cannot.
    @discardableResult
    public func commitTransfer(_ preview: ReviewImportPreview, selecting groups: Set<String> = []) throws
        -> ReviewSnapshot {
        try Task.checkCancellation()
        let (next, revision) = try preview.replacement(selecting: groups)
        let intent: WriteIntent = switch preview.kind {
        case .study: .confirmedStudyRestore(previewRecovered: preview.recoveredPrevious)
        case .flashcards: .edit
        }
        return try publish(next, replacing: revision, intent: intent)
    }

    private enum WriteIntent {
        case edit
        case confirmedStudyRestore(previewRecovered: Bool)
    }

    private func publish(_ next: WebStudyBackup, replacing expected: UUID?, intent: WriteIntent) throws
        -> ReviewSnapshot {
        let prior = try read()
        switch intent {
        case .edit:
            guard !prior.recoveredPrevious else { throw ReviewDataError.recoveryRequired }
        case .confirmedStudyRestore(let previewRecovered):
            // A previously healthy revision can reappear as the fallback for a
            // newer generation. That requires a new preview with the warning.
            guard prior.recoveredPrevious == previewRecovered else { throw ReviewDataError.staleRevision }
        }
        guard prior.revision == expected else { throw ReviewDataError.staleRevision }
        let bytes = try next.export(includeProfile: true)
        let id = UUID()
        let destination = file(id)
        let manager = FileManager.default
        try manager.createDirectory(at: directory, withIntermediateDirectories: true)
        var published = false
        defer {
            if !published { OwnedFile.unlinkRegular(destination) }
        }
        // Never await in the transaction. Incomplete generations are not addressable
        // until the single same-directory atomic publication succeeds.
        #if os(iOS)
        let options: Data.WritingOptions = [.atomic, .completeFileProtection]
        #else
        let options: Data.WritingOptions = .atomic
        #endif
        try bytes.write(to: destination, options: options)
        try checkpoint(.staged)
        guard try Data(contentsOf: destination) == bytes else { throw ReviewDataError.unreadableSnapshot }
        // Only validated groups are written. Drop the import-only metadata as a fresh read would.
        let study = next.selecting(Set(next.includedGroups))
        let verified = ReviewSnapshot(revision: id, study: study, recoveredPrevious: false, activeGeneration: id)
        let manifest = Manifest(version: 1, current: id, previous: prior.revision)
        let index = try JSONEncoder().encode(manifest)
        try checkpoint(.beforePublication)
        try index.write(to: manifestURL, options: options)
        published = true
        #if canImport(CryptoKit)
        cache = (id, SHA256.hash(data: bytes), study)
        #endif
        try checkpoint(.afterPublication)
        // Orphans from interrupted writes are never restored. Retain one previous
        // generation and clean up only managed UUID files, not arbitrary app files.
        if let children = try? manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            for url in children where url.pathExtension == "json" {
                guard let candidate = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
                      url.lastPathComponent == candidate.uuidString + ".json",
                      candidate != id, candidate != prior.revision else { continue }
                OwnedFile.unlinkRegular(url)
            }
        }
        return verified
    }
}
