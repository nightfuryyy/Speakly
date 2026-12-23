#if os(iOS)
import AVFoundation
import SpeaklyCore

/// The one place that picks the iPhone voice for English samples.
public enum DeviceVoices {
    /// Apple US English only, clearest first. Personal and novelty voices are never used.
    public static func sample() -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.lowercased() == "en-us" && $0.identifier.hasPrefix("com.apple.")
                && !$0.voiceTraits.contains(.isPersonalVoice) && !$0.voiceTraits.contains(.isNoveltyVoice)
        }
        let usual = AVSpeechSynthesisVoice(language: "en-US")?.identifier
        let best = DeviceVoiceChoice.best(voices.map {
            DeviceVoiceChoice(identifier: $0.identifier, quality: $0.quality.rawValue,
                              isSystemDefault: $0.identifier == usual)
        })
        return voices.first { $0.identifier == best?.identifier }
    }

    /// Only the compact voice is installed; a clearer one is a free download in iOS Settings.
    public static func onlyCompact() async -> Bool { sample()?.quality == .default }
}
#endif
