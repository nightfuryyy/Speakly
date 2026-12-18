#if os(iOS)
import AVFoundation
import SpeaklyCore

/// Used only after the recorder has activated .playAndRecord. Never switch the
/// category to .playback mid-take or request microphone permission here.
@MainActor
public final class DeviceAdvancedShadow: AdvancedShadow {
    private let speaker = AVSpeechSynthesizer()

    public init() {
        speaker.usesApplicationAudioSession = true
    }

    public func start(_ text: String) -> Bool {
        stop()
        guard AVAudioSession.sharedInstance().category == .playAndRecord,
              !text.isEmpty, text.count <= 600,
              let voice = AVSpeechSynthesisVoice.speechVoices().first(where: {
                  $0.language.lowercased() == "en-us" && !$0.voiceTraits.contains(.isPersonalVoice)
                      && !$0.voiceTraits.contains(.isNoveltyVoice)
              }) else { return false }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        speaker.speak(utterance)
        return true
    }

    public func stop() {
        speaker.stopSpeaking(at: .immediate)
    }
}
#endif
