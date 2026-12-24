#if canImport(CryptoKit)
import CryptoKit
import Foundation
#if os(iOS)
import AVFoundation
#endif

/// Only exact catalog entries can resolve to bundled audio. The digest also
/// prevents a truncated or replaced recording from masking the offline voice.
struct SampleAudio: Sendable {
    static let bundled = SampleAudio(root: Bundle.main.bundleURL.appending(path: "SampleAudio"))
    let root: URL
    private let index: [String: String]

    init(root: URL) {
        self.root = root
        index = (try? JSONDecoder().decode([String: String].self,
            from: Data(contentsOf: root.appending(path: "index.json")))) ?? [:]
    }

    func recording(_ text: String) -> Data? {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let digest = index[line], digest.count == 64, digest.allSatisfy(\.isHexDigit),
              let data = try? Data(contentsOf: root.appending(path: digest + ".m4a")),
              !data.isEmpty, SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == digest
        else { return nil }
        return data
    }

    #if os(iOS)
    @MainActor func preferredPlayer(_ text: String) async -> AVAudioPlayer? {
        if let recording = player(text) { return recording }
        guard !Task.isCancelled,
              let data = await LocalSpeech.shared.sample(text, sentence: .female, within: .seconds(1)),
              !Task.isCancelled else { return nil }
        return try? AVAudioPlayer(data: data)
    }

    @MainActor func player(_ text: String) -> AVAudioPlayer? {
        guard let data = recording(text), let player = try? AVAudioPlayer(data: data),
              player.duration.isFinite, player.duration > 0 else { return nil }
        return player
    }
    #endif
}
#endif
