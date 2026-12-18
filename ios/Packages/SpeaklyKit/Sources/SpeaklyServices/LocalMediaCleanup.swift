import Foundation
import SpeaklyCore
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Sandbox-only helper: never pass URLs from Files. Unlike removeItem,
/// POSIX unlink cannot recursively remove a directory even if it appears
/// between the metadata check and removal.
enum OwnedFile {
    static func hasType(_ url: URL, _ expected: FileAttributeType) -> Bool {
        guard url.isFileURL else { return false }
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return attributes?[.type] as? FileAttributeType == expected
    }

    @discardableResult
    static func unlinkRegular(_ url: URL) -> Bool {
        guard hasType(url, .typeRegular) else { return false }
        return url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return false }
            return unlink(path) == 0
        }
    }
}

/// The session directory is private to the app. Do not recursively remove a
/// folder because its name happens to parse as a UUID. Only the exact layout
/// written by LocalCopies (one regular track or an empty staging folder)
/// qualifies. No URLs from the document picker reach this API.
enum LocalMediaCleanup {
    static func isDirectory(_ url: URL) -> Bool {
        OwnedFile.hasType(url, .typeDirectory)
    }

    static func clearIndex(in folder: URL) throws {
        guard isDirectory(folder) else { throw LocalTrackError.invalidFile }
        guard OwnedFile.unlinkRegular(folder.appendingPathComponent("positions.json", isDirectory: false))
        else { throw LocalTrackError.invalidFile }
    }

    static func discard(_ id: UUID, in root: URL) {
        guard isDirectory(root) else { return }
        let folder = root.appendingPathComponent(id.uuidString, isDirectory: true)
        guard isDirectory(folder),
              let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil),
              files.count <= 1 else { return }
        if let track = files.first {
            let ext = track.pathExtension
            guard LocalTrack.extensions.contains(ext), track.lastPathComponent == "track." + ext else { return }
            guard OwnedFile.unlinkRegular(track) else { return }
        }
        // If the contents changed concurrently, rmdir fails without removing them.
        folder.withUnsafeFileSystemRepresentation { path in
            if let path { _ = rmdir(path) }
        }
    }

    static func sweep(_ root: URL) throws {
        guard isDirectory(root) else { throw LocalTrackError.invalidFile }
        for folder in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) {
            guard let id = UUID(uuidString: folder.lastPathComponent),
                  id.uuidString == folder.lastPathComponent else { continue }
            discard(id, in: root)
        }
    }
}
