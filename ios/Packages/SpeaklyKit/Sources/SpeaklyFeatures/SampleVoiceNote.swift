#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// Says where a sentence goes before the learner taps Listen. Shows nothing for the device voice.
struct SampleVoiceNote: View {
    let voices: [AIVoice]
    let english: Bool

    var body: some View {
        if let names = Self.names(voices, english: english) {
            Text(english ? "AI voice. Listening may send this sentence to \(names). If unavailable, playback stays on device."
                         : "Giọng AI. Khi nghe, câu này có thể được gửi tới \(names). Nếu dịch vụ không khả dụng, máy sẽ đọc thay.")
                .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("sample.voice.note")
        }
    }

    static func names(_ voices: [AIVoice], english: Bool) -> String? {
        guard let first = voices.first?.vendor.title else { return nil }
        guard voices.count > 1, let next = voices.last?.vendor.title else { return first }
        return first + (english ? ", or \(next) if that fails" : ", hoặc \(next) nếu lỗi")
    }
}

private struct SampleVoices: ViewModifier {
    let session: (any AIClient)?
    @Binding var voices: [AIVoice]
    @Environment(\.speaklyAISettingsEpoch) private var epoch

    func body(content: Content) -> some View {
        content.task(id: epoch) {
            let latest = await session?.snapshot().sampleVoices ?? []
            if !Task.isCancelled && voices != latest { voices = latest }
        }
    }
}

extension View {
    /// Keeps `voices` in step with the AI settings the learner last left.
    func sampleVoices(from session: (any AIClient)?, into voices: Binding<[AIVoice]>) -> some View {
        modifier(SampleVoices(session: session, voices: voices))
    }
}
#endif
