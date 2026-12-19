import Dispatch
import Foundation
import SpeaklyCore

public enum ReviewTransferKind: String, Sendable {
    case study, flashcards

    var maximumBytes: Int {
        switch self {
        case .study: WebStudyBackup.maximumBytes
        case .flashcards: WebStudyBackup.cardFileMaximumBytes
        }
    }
}

// The codec understands all web groups for compatibility. Files in the app
// offer only groups actually read/written by the native review store; never
// advertise a restore to a shadow copy of a different feature's data.
private let activeStudyGroups: Set<String> = [
    "speakly-stats", "speakly-stars", "speakly-review", "speakly-rate",
    "speakly-flashcards", WebStudyBackup.interviewProfileGroup,
    MediaDictationHistory.scoresGroup, MediaDictationHistory.mistakesGroup,
    LearningBackup.routine, LearningBackup.drills, LearningBackup.filters,
]

/// A projection prepared from one exact revision; constructing it never writes to disk.
public struct ReviewImportPreview: Sendable {
    public let kind: ReviewTransferKind
    public let availableGroups: [String]
    public let skippedGroupCount: Int
    public let skippedInterviewProfile: Bool
    public let addedCards: Int
    public let restoredSchedules: Int
    public let recoveredPrevious: Bool
    private let revision: UUID?
    private let base: WebStudyBackup
    private let incoming: WebStudyBackup

    init(data: Data, kind: ReviewTransferKind, snapshot: ReviewSnapshot,
         includeProfile: Bool, starterIDs: Set<String>) throws {
        self.kind = kind
        self.revision = snapshot.revision
        self.base = snapshot.study
        self.recoveredPrevious = snapshot.recoveredPrevious
        switch kind {
        case .study:
            let backup = try WebStudyBackup.read(data, includeProfile: includeProfile)
            incoming = try MediaDictationHistory.transferProjection(backup.selecting(activeStudyGroups))
            availableGroups = incoming.includedGroups
            guard !availableGroups.isEmpty else { throw ReviewDataError.emptyBackup }
            skippedGroupCount = backup.skippedGroupCount + (backup.includedGroups.count - availableGroups.count)
            skippedInterviewProfile = backup.skippedInterviewProfile
            addedCards = 0
            restoredSchedules = 0
        case .flashcards:
            var deck = try base.deck()
            let result = try deck.mergeCards(data, starterIDs: starterIDs)
            var backup = WebStudyBackup()
            try backup.updateDeck(deck)
            incoming = backup
            availableGroups = []
            skippedGroupCount = 0
            skippedInterviewProfile = false
            addedCards = result.added
            restoredSchedules = result.restored
        }
    }

    /// For full backups, omitted groups never replace existing data.
    func replacement(selecting groups: Set<String>) throws -> (WebStudyBackup, UUID?) {
        switch kind {
        case .study:
            guard !groups.isEmpty, groups.isSubset(of: availableGroups) else {
                throw ReviewDataError.emptyBackup
            }
            return (base.applying(incoming.selecting(groups)), revision)
        case .flashcards:
            guard addedCards > 0 || restoredSchedules > 0 else { throw ReviewDataError.emptyBackup }
            return (base.applying(incoming), revision)
        }
    }
}

fileprivate struct ReviewExportSource: Sendable {
    let store: ReviewSnapshotStore
    let snapshot: ReviewSnapshot

    func requireCurrent() async throws {
        try Task.checkCancellation()
        let current: ReviewSnapshot
        do { current = try await store.read() }
        catch {
            try Task.checkCancellation()
            throw ReviewDataError.staleRevision
        }
        try Task.checkCancellation()
        // Equality covers the manifest's active generation, loaded revision,
        // recovery status and canonical data, not just the fallback UUID.
        guard current == snapshot else { throw ReviewDataError.staleRevision }
    }
}

/// Validated data is held privately until the OS asks for bytes. An old Files
/// picker cannot hand out a snapshot which changed after the learner confirmed it.
public struct ReviewPreparedExport: Sendable {
    fileprivate let source: ReviewExportSource
    fileprivate let payload: Data

    public func bytesForTransfer() async throws -> Data {
        try await source.requireCurrent()
        return payload
    }
}

public struct ReviewExportPreview: Sendable {
    public let kind: ReviewTransferKind
    public let availableGroups: [String]
    public let cardCount: Int
    public let scheduledCount: Int
    public let recoveredPrevious: Bool
    private let backup: WebStudyBackup
    private let deck: ReviewDeck?
    private let source: ReviewExportSource

    init(kind: ReviewTransferKind, snapshot: ReviewSnapshot, store: ReviewSnapshotStore) throws {
        source = ReviewExportSource(store: store, snapshot: snapshot)
        self.kind = kind
        self.recoveredPrevious = snapshot.recoveredPrevious
        self.backup = try MediaDictationHistory.transferProjection(snapshot.study.selecting(activeStudyGroups))
        switch kind {
        case .study:
            availableGroups = backup.includedGroups
            guard !availableGroups.isEmpty else { throw ReviewDataError.emptyBackup }
            cardCount = 0
            scheduledCount = 0
            deck = nil
        case .flashcards:
            let deck = try backup.deck()
            availableGroups = []
            cardCount = deck.cards.count
            scheduledCount = deck.schedule.count
            self.deck = deck
        }
    }

    public func prepareTransfer(selecting groups: Set<String>, includeProfile: Bool = false,
                                at date: Date = Date()) async throws -> ReviewPreparedExport {
        try await source.requireCurrent()
        let data = try await ReviewFileTransfer.inBackground {
            if let deck { return try deck.cardFile() }
            guard groups.isSubset(of: availableGroups) else { throw ReviewDataError.invalidEntry }
            return try backup.selecting(groups).export(at: date, includeProfile: includeProfile)
        }
        try await source.requireCurrent()
        return ReviewPreparedExport(source: source, payload: data)
    }

    public func export(selecting groups: Set<String>, includeProfile: Bool = false,
                       at date: Date = Date()) async throws -> Data {
        try await prepareTransfer(selecting: groups, includeProfile: includeProfile, at: date).payload
    }
}

public enum ReviewFileTransfer {
    public static func prepareImport(url: URL, kind: ReviewTransferKind, store: ReviewSnapshotStore,
                                     includeProfile: Bool = false, starterIDs: Set<String> = []) async throws
        -> ReviewImportPreview {
        let read = CoordinatedReviewRead()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            // Read the selected file before taking the snapshot: cloud files can take time to materialize.
            let bytes = try await inBackground { try read.load(url, maximum: kind.maximumBytes) }
            try Task.checkCancellation()
            let snapshot = try await store.read()
            let preview = try await inBackground {
                try read.checkCancellation()
                return try ReviewImportPreview(data: bytes, kind: kind, snapshot: snapshot,
                                               includeProfile: includeProfile, starterIDs: starterIDs)
            }
            try Task.checkCancellation()
            return preview
        } onCancel: {
            read.cancel()
        }
    }

    public static func prepareExport(kind: ReviewTransferKind, store: ReviewSnapshotStore) async throws
        -> ReviewExportPreview {
        let snapshot = try await store.read()
        try Task.checkCancellation()
        return try await inBackground { try ReviewExportPreview(kind: kind, snapshot: snapshot, store: store) }
    }

    // Files providers may block while fetching a selected file. Do not wait synchronously on SwiftUI
    // or on a Swift cooperative executor.
    fileprivate static func inBackground<T: Sendable>(
        _ operation: @escaping @Sendable () throws -> T
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try operation() })
            }
        }
    }
}

/// Cancellation state is locked; Foundation explicitly allows coordinator.cancel() from any thread.
/// The coordinator handles only one read and is otherwise used on the background queue.
private final class CoordinatedReviewRead: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    #if canImport(Darwin)
    private let coordinator = NSFileCoordinator(filePresenter: nil)
    #endif

    func cancel() {
        lock.withLock { cancelled = true }
        #if canImport(Darwin)
        coordinator.cancel()
        #endif
    }

    func checkCancellation() throws {
        if lock.withLock({ cancelled }) { throw CancellationError() }
    }

    func load(_ url: URL, maximum: Int) throws -> Data {
        guard url.isFileURL else { throw ReviewDataError.invalidDocument }
        try checkCancellation()
        #if canImport(Darwin)
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        // A locally accessible URL can return false for startAccessing. The OS still controls access.
        var accessError: NSError?
        var read: Result<Data, Error>?
        coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &accessError) { selected in
            read = Result { try readRegularFile(selected, maximum: maximum) }
        }
        try checkCancellation()
        if let accessError { throw accessError }
        guard let read else { throw ReviewDataError.invalidDocument }
        return try read.get()
        #else
        return try readRegularFile(url, maximum: maximum)
        #endif
    }

    private func readRegularFile(_ url: URL, maximum: Int) throws -> Data {
        try checkCancellation()
        let details = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard details.isRegularFile == true, details.isSymbolicLink != true else {
            throw ReviewDataError.invalidDocument
        }
        if let size = details.fileSize, size > maximum { throw ReviewDataError.fileTooLarge }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var data = Data()
        // Enforce the cap during reads too, not only in provider metadata.
        while true {
            try checkCancellation()
            let next = try handle.read(upToCount: min(64 * 1024, maximum + 1 - data.count)) ?? Data()
            if next.isEmpty { return data }
            guard next.count <= maximum - data.count else { throw ReviewDataError.fileTooLarge }
            data.append(next)
        }
    }
}
