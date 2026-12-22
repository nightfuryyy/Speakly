#if os(iOS)
import SpeaklyDesign
import SwiftUI

/// Offered once, after a first recording, when samples come from the compact iPhone voice.
struct BetterVoiceTip: View {
    let english: Bool
    let onlyCompactVoice: @Sendable () async -> Bool
    @AppStorage("speakly.voice.tipDismissed") private var dismissed = false
    @State private var useful = false
    @Environment(\.scenePhase) private var phase

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        Group {
            if useful && !dismissed {
                HStack(spacing: 0) {
                    Text(t("Giọng mẫu hơi máy móc?", "Sample voice sounds robotic?"))
                        .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                    SpeaklyInfoButton(t("Tải giọng tự nhiên hơn", "Get a more natural voice"), message: t(
                        "Miễn phí từ Apple: mở Cài đặt iOS → Trợ năng → Đọc & Nói (hoặc Nội dung được đọc) → Giọng nói → Tiếng Anh, rồi tải một giọng Mỹ có chữ Nâng cao hoặc Cao cấp. Speakly sẽ tự dùng giọng đó.\n\nHoặc thêm khóa Groq hay Gemini trong Cài đặt AI để nghe giọng AI.",
                        "Free from Apple: open iOS Settings → Accessibility → Read & Speak (or Spoken Content) → Voices → English, then download a US voice marked Enhanced or Premium. Speakly uses it automatically.\n\nOr add a Groq or Gemini key in AI settings to hear an AI voice."),
                                      identifier: "today.voice.tip")
                    Button { dismissed = true } label: {
                        Image(systemName: "xmark").font(.caption.weight(.semibold)).foregroundStyle(SpeaklyWeb.muted)
                            .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t("Ẩn gợi ý giọng mẫu", "Hide voice tip"))
                    .accessibilityIdentifier("today.voice.tip.dismiss")
                }
            }
        }
        // Back from iOS Settings with a new voice, the tip goes away by itself.
        .task(id: phase) {
            guard phase == .active, !dismissed else { return }
            useful = await onlyCompactVoice()
        }
    }
}
#endif
