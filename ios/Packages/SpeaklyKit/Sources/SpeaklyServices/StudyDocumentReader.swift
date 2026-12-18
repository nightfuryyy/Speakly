import Dispatch
import Foundation
import SpeaklyCore

/// Testable boundary for a single coordinated read. Only cancel may be called
/// from outside the Files worker. It must return promptly.
protocol StudyDocumentCoordinating: Sendable {
    func read(_ url: URL, check: @Sendable () throws -> Void) throws -> Data
    func cancel()
}

// Foundation permits cancel() from any thread; everything else is owned by
// the worker. Scoped access is bounded to this one read, with no bookmark.
private final class StudyFileCoordinator: StudyDocumentCoordinating, @unchecked Sendable {
    #if canImport(Darwin)
    private let coordinator = NSFileCoordinator(filePresenter: nil)
    #endif

    func cancel() {
        #if canImport(Darwin)
        coordinator.cancel()
        #endif
    }

    func read(_ url: URL, check: @Sendable () throws -> Void) throws -> Data {
        try check()
        #if canImport(Darwin)
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        try check()
        let link = try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink
        guard link != true else { throw StudyDocumentIssue.unsupported }
        try check()
        var issue: NSError?
        var result: Result<Data, any Error>?
        coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &issue) { selected in
            result = Result { try StudyDocumentBytes.read(selected, limit: StudyPack.limit, check: check) }
        }
        try check()
        guard issue == nil, let result else { throw StudyDocumentIssue.storage }
        return try result.get()
        #else
        return try StudyDocumentBytes.read(url, limit: StudyPack.limit, check: check)
        #endif
    }
}

enum StudyDocumentBytes {
    static func read(_ url: URL, limit: Int, check: () throws -> Void) throws -> Data {
        try check()
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard url.isFileURL, values.isRegularFile == true, values.isSymbolicLink == false else {
            throw StudyDocumentIssue.unsupported
        }
        if let size = values.fileSize, size > limit { throw StudyDocumentIssue.tooLarge }
        let input = try FileHandle(forReadingFrom: url)
        defer { try? input.close() }
        var data = Data()
        while true {
            try check()
            let room = limit - data.count
            let next = try input.read(upToCount: min(room + 1, 128 * 1_024)) ?? Data()
            try check()
            if next.isEmpty { break }
            guard next.count <= room else { throw StudyDocumentIssue.tooLarge }
            data.append(next)
        }
        guard values.fileSize == nil || values.fileSize == data.count else { throw StudyDocumentIssue.storage }
        return data
    }
}

/// One work slot across all production document stores. If a Files provider
/// lingers after a timeout/cancel, the caller recovers immediately while that
/// one slot stays occupied until the provider actually returns.
final class StudyDocumentReader: @unchecked Sendable {
    static let shared = StudyDocumentReader()
    private let worker = DispatchQueue(label: "speakly.study.files", qos: .userInitiated)
    private let lock = NSLock()
    private var occupied = false // protected by lock
    private let timeoutMS: Int
    private let makeCoordinator: @Sendable () -> any StudyDocumentCoordinating

    convenience init() {
        self.init(makeCoordinator: { StudyFileCoordinator() })
    }

    init(timeoutMS: Int = 20_000, makeCoordinator: @escaping @Sendable () -> any StudyDocumentCoordinating) {
        self.timeoutMS = max(1, min(timeoutMS, 60_000))
        self.makeCoordinator = makeCoordinator
    }

    func preview(_ url: URL) async throws -> StudyPack {
        guard url.isFileURL, url.host?.isEmpty != false, url.pathExtension.lowercased() == "json",
              url.query == nil, url.fragment == nil else { throw StudyDocumentIssue.unsupported }
        try Task.checkCancellation()
        let ticket = StudyReadTicket()
        let pack: StudyPack = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard ticket.attach(continuation) else { return }
                guard reserve() else {
                    ticket.finish(.failure(StudyDocumentIssue.busy))
                    return
                }
                DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + .milliseconds(timeoutMS)) {
                    [weak ticket] in
                    ticket?.abort(StudyDocumentIssue.timedOut)
                }
                worker.async { [self] in
                    let result = Result {
                        try ticket.check()
                        let coordinator = makeCoordinator()
                        try ticket.setCoordinator(coordinator)
                        let data = try coordinator.read(url, check: ticket.check)
                        try ticket.check()
                        return try StudyPack(data: data, checkCancellation: ticket.check)
                    }
                    lock.withLock { occupied = false }
                    ticket.finish(result)
                }
            }
        } onCancel: {
            ticket.abort(CancellationError())
        }
        try Task.checkCancellation()
        return pack
    }

    private func reserve() -> Bool {
        lock.withLock {
            guard !occupied else { return false }
            occupied = true
            return true
        }
    }
}

/// Completes exactly once, including cancellation before continuation setup.
/// Do not hold a lock while cancelling Foundation work or resuming Swift.
private final class StudyReadTicket: @unchecked Sendable {
    typealias Completion = CheckedContinuation<StudyPack, any Error>
    private let lock = NSLock()
    private var continuation: Completion?
    private var terminal: Result<StudyPack, any Error>?
    private var coordinator: (any StudyDocumentCoordinating)?

    func attach(_ next: Completion) -> Bool {
        let finished = lock.withLock {
            if terminal == nil { continuation = next }
            return terminal
        }
        guard let finished else { return true }
        next.resume(with: finished)
        return false
    }

    func setCoordinator(_ value: any StudyDocumentCoordinating) throws {
        let finished = lock.withLock {
            if terminal == nil { coordinator = value }
            return terminal
        }
        if let finished { _ = try finished.get(); throw CancellationError() }
    }

    func check() throws {
        if case .failure(let cause)? = lock.withLock({ terminal }) { throw cause }
    }

    func abort(_ cause: any Error) { transition(.failure(cause), cancel: true) }
    func finish(_ result: Result<StudyPack, any Error>) { transition(result, cancel: false) }

    private func transition(_ result: Result<StudyPack, any Error>, cancel: Bool) {
        let taken: (Completion?, (any StudyDocumentCoordinating)?)? = lock.withLock {
            guard terminal == nil else { return nil }
            terminal = result
            let value = (continuation, coordinator)
            continuation = nil
            coordinator = nil
            return value
        }
        if cancel { taken?.1?.cancel() }
        taken?.0?.resume(with: result)
    }
}
