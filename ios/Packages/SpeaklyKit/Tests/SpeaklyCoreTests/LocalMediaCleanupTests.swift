import Foundation
import Testing
@testable import SpeaklyServices

@Test func mediaSweepChecksExactLayoutAndDoesNotFollowSymlinks() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }
    func folder() throws -> URL {
        let directory = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try fm.createDirectory(at: directory, withIntermediateDirectories: false)
        return directory
    }
    let valid = try folder()
    try Data([0]).write(to: valid.appendingPathComponent("track.mp3"))
    let unknown = try folder()
    try Data([1]).write(to: unknown.appendingPathComponent("keep.json"))
    try Data([2]).write(to: unknown.appendingPathComponent("track.mp3"))
    let source = root.appendingPathComponent("original.wav")
    try Data([3]).write(to: source)
    let linked = try folder().appendingPathComponent("track.wav")
    try fm.createSymbolicLink(at: linked, withDestinationURL: source)
    let fake = root.appendingPathComponent(UUID().uuidString)
    try fm.createSymbolicLink(at: fake, withDestinationURL: unknown)
    try LocalMediaCleanup.sweep(root)
    #expect(!fm.fileExists(atPath: valid.path))
    #expect(try Data(contentsOf: unknown.appendingPathComponent("track.mp3")) == Data([2]))
    #expect(try Data(contentsOf: source) == Data([3]))
    #expect(fm.fileExists(atPath: linked.path) && fm.fileExists(atPath: fake.path))
}

@Test func explicitlyClearingUnreadableBookmarkIndexCannotDeleteUserFiles() throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: root) }
    let index = root.appendingPathComponent("positions.json")
    try Data("malformed".utf8).write(to: index)
    try LocalMediaCleanup.clearIndex(in: root)
    #expect(!fm.fileExists(atPath: index.path))
    try fm.createDirectory(at: index, withIntermediateDirectories: false)
    #expect(throws: (any Error).self) { try LocalMediaCleanup.clearIndex(in: root) }
    #expect(fm.fileExists(atPath: index.path))
}
