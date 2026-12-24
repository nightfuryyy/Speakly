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

    private var prepared: (String, AVAudioPlayer)?
    private var player: AVAudioPlayer?

    public func prepare(_ text: String) async {
        prepared = nil
        if let audio = await SampleAudio.bundled.preferredPlayer(text), !Task.isCancelled {
            prepared = (text, audio)
        }
    }

    public func start(_ text: String) -> Bool {
        let clip = prepared
        stop()
        guard AVAudioSession.sharedInstance().category == .playAndRecord,
              !text.isEmpty, text.count <= 600 else { return false }
        if let (line, audio) = clip, line == text, audio.play() {
            player = audio
            return true
        }
        guard let voice = DeviceVoices.sample() else { return false }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = voice
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        speaker.speak(utterance)
        return true
    }

    public func stop() {
        prepared = nil
        player?.stop()
        player = nil
        speaker.stopSpeaking(at: .immediate)
    }
}
#endif
