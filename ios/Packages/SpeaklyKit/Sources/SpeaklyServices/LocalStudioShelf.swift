import Dispatch
import Foundation
import SpeaklyCore

public actor LocalStudioShelf: StudioShelf {
    private struct Wire: Codable {
        struct Item: Codable {
            let id: UUID
            let exercise: Data
        }
        let version: Int
        var entries: [Item]
    }

    private let path: URL
    private static let capacity = StudioShelfLimit.exercises
    private static let maximumFileBytes = 7_000_000

    public init(directory: URL) {
        path = directory.appendingPathComponent("SpeaklyStudio-v1.json")
    }

    private func read() throws -> (Wire, [StudioSavedExercise]) {
        let bytes: Data
        do { bytes = try Self.readBounded(path, maximum: Self.maximumFileBytes) }
        catch CocoaError.fileReadNoSuchFile { return (Wire(version: 1, entries: []), []) }
        catch CocoaError.fileNoSuchFile { return (Wire(version: 1, entries: []), []) }
        let raw = try JSONDecoder().decode(Wire.self, from: bytes)
        guard raw.version == 1, raw.entries.count <= Self.capacity,
              Set(raw.entries.map(\.id)).count == raw.entries.count else { throw StudioIssue.invalidExercise }
        return (raw, try raw.entries.map { .init(id: $0.id, exercise: try StudioExercise.read($0.exercise)) })
    }

    private func write(_ data: Wire) throws {
        let bytes = try JSONEncoder().encode(data)
        guard bytes.count <= Self.maximumFileBytes else { throw StudioIssue.tooLarge }
        try Task.checkCancellation()
        try FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
        #if os(iOS)
        try bytes.write(to: path, options: [.atomic, .completeFileProtection])
        #else
        try bytes.write(to: path, options: .atomic)
        #endif
    }

    public func saved() throws -> [StudioSavedExercise] { try read().1 }

    public func save(_ exercise: StudioExercise) throws -> StudioSavedExercise {
        var (wire, validated) = try read()
        if let existing = validated.first(where: { $0.exercise == exercise }) { return existing }
        guard validated.count < Self.capacity else { throw StudioIssue.shelfFull }
        let normalized = try exercise.export()
        let verified = try StudioExercise.read(normalized)
        let id = UUID()
        wire.entries.insert(.init(id: id, exercise: normalized), at: 0)
        try write(wire)
        return StudioSavedExercise(id: id, exercise: verified)
    }

    public func remove(id: UUID) throws {
        var (wire, _) = try read()
        guard let index = wire.entries.firstIndex(where: { $0.id == id }) else { return }
        wire.entries.remove(at: index)
        try write(wire)
    }

    public nonisolated func prepareFile(at url: URL) async throws -> StudioExercise {
        try Task.checkCancellation()
        let bytes: Data = try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result {
                    guard url.isFileURL else { throw StudioIssue.invalidExercise }
                    #if canImport(Darwin)
                    let accessed = url.startAccessingSecurityScopedResource()
                    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                    let coordinator = NSFileCoordinator(filePresenter: nil)
                    var coordinationError: NSError?
                    var result: Result<Data, any Error>?
                    coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &coordinationError) {
                        selected in
                        result = Result { try Self.readBounded(selected, maximum: StudioExercise.maximumFileBytes) }
                    }
                    if let coordinationError { throw coordinationError }
                    guard let result else { throw StudioIssue.invalidExercise }
                    return try result.get()
                    #else
                    return try Self.readBounded(url, maximum: StudioExercise.maximumFileBytes)
                    #endif
                })
            }
        }
        try Task.checkCancellation()
        return try StudioExercise.read(bytes)
    }

    private static func readBounded(_ url: URL, maximum: Int) throws -> Data {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else { throw StudioIssue.invalidExercise }
        if let size = values.fileSize, size > maximum { throw StudioIssue.tooLarge }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var buffer = Data()
        while true {
            let chunk = try handle.read(upToCount: min(32_768, maximum + 1 - buffer.count)) ?? Data()
            if chunk.isEmpty { return buffer }
            guard chunk.count <= maximum - buffer.count else { throw StudioIssue.tooLarge }
            buffer.append(chunk)
        }
    }
}
