#if canImport(CryptoKit)
import CryptoKit
import Foundation
import Testing
@testable import SpeaklyServices

@Test func bundledSampleRequiresExactTextAndIntactBytes() throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let line = "A medium, please."
    let bytes = Data("fixture".utf8)
    let digest = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    let file = folder.appending(path: digest + ".m4a")
    let manifest = folder.appending(path: "index.json")
    #expect(SampleAudio(root: folder).recording(line) == nil)
    try JSONEncoder().encode([line: digest]).write(to: manifest)
    let audio = SampleAudio(root: folder)
    #expect(audio.recording(line) == nil)
    try bytes.write(to: file)
    #expect(audio.recording(" \(line)\n") == bytes)
    #expect(audio.recording("A medium, please?") == nil)
    try Data("damaged".utf8).write(to: file)
    #expect(audio.recording(line) == nil)
}
#endif
