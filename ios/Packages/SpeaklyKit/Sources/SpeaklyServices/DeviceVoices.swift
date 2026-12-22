#if os(iOS)
import AVFoundation

/// The one place that picks the iPhone voice for English samples.
public enum DeviceVoices {
    /// Apple US English only, best quality first. Personal and novelty voices are never used.
    public static func sample() -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.lowercased() == "en-us" && $0.identifier.hasPrefix("com.apple.")
                && !$0.voiceTraits.contains(.isPersonalVoice) && !$0.voiceTraits.contains(.isNoveltyVoice)
        }
        .max { $0.quality.rawValue < $1.quality.rawValue }
    }

    /// Only the compact voice is installed; a clearer one is a free download in iOS Settings.
    public static func onlyCompact() async -> Bool { sample()?.quality == .default }
}
#endif
