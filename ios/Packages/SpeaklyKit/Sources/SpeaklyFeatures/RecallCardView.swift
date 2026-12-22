#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// Transient answer only; a comparison never writes a schedule automatically.
struct RecallCardView<Grades: View>: View {
    let card: ReviewCard
    let english: Bool
    @Binding var reverse: Bool
    @Binding var recall: Bool
    let makeAudio: @MainActor () -> any PronunciationAudio
    @ViewBuilder let grades: () -> Grades

    @State private var answer = ""
    @State private var checked = false
    @State private var revealed = false
    @State private var player: PronunciationPlayback?
    @FocusState private var focused: Bool
    @Environment(\.scenePhase) private var phase
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(t("Cách ôn", "Review mode"), selection: $recall) {
                Text(t("Lật thẻ", "Flip")).tag(false)
                Text(t("Gõ đáp án", "Type")).tag(true)
            }.pickerStyle(.segmented)
            Button { reverse.toggle() } label: {
                Label(reverse ? t("Việt → Anh", "Vietnamese → English") : t("Anh → Việt", "English → Vietnamese"),
                      systemImage: "arrow.left.arrow.right")
                    .frame(minHeight: 44)
            }
            .accessibilityHint(t("Đổi chiều thẻ", "Reverse this card"))
            .accessibilityIdentifier("review.reverse")

            Text(reverse ? card.back : card.front)
                .font(.title2.bold())
                .accessibilityIdentifier("review.front")
            if revealed {
                Text(reverse ? card.front : card.back)
                    .font(.title3)
                    .accessibilityIdentifier("review.solution")
                if let example = card.example, !example.isEmpty { Text(example).foregroundStyle(SpeaklyWeb.muted) }
            }
            if !reverse || revealed { listen }
            if revealed {
                if checked { comparison }
                Text(t("Bạn nhớ thẻ này đến đâu?", "How well did you remember it?")).font(.callout)
                grades()
            } else {
                if recall { entry }
                Button(t("Xem đáp án", "Reveal answer")) { focused = false; revealed = true }
                    .buttonStyle(SpeaklySecondaryButtonStyle())
                    .accessibilityIdentifier("review.reveal")
            }
        }
        .buttonStyle(.borderless)
        .onChange(of: reverse) { reset() }
        .onChange(of: recall) { reset() }
        .onChange(of: card) { reset() }
        // Hide a revealed answer after leaving the app, but never an answer still being typed.
        .onChange(of: phase) { _, new in
            guard new == .background else { return }
            if revealed { reset() } else { player?.cancel() }
        }
        .onDisappear { player?.cancel() }
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    private var entry: some View {
        // Keep the check action beside the text field when the keyboard
        // shrinks the list. At accessibility sizes use two unconstrained rows.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        return layout {
            TextField(reverse ? t("Gõ tiếng Anh", "Enter English") : t("Gõ tiếng Việt", "Enter Vietnamese"),
                      text: $answer, axis: .vertical)
                .lineLimit(1...6)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .speaklyInput()
                .focused($focused)
                .accessibilityIdentifier("review.typed")
                .onChange(of: answer) { _, new in
                    if new.count > 800 { answer = String(new.prefix(800)) }
                }
            Button(t("Kiểm tra", "Check")) {
                focused = false
                checked = true
                revealed = true
            }
            .buttonStyle(SpeaklyPrimaryButtonStyle())
            .controlSize(.large)
            .fixedSize()
            .disabled(answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("review.check")
        }
        .toolbar {
            if focused {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(t("Xong", "Done")) { focused = false }
                        .accessibilityIdentifier("review.dismissKeyboard")
                }
            }
        }
    }

    @ViewBuilder private var comparison: some View {
        if card.matches(answer, reversed: reverse) {
            HStack {
                Image(systemName: "checkmark.circle").accessibilityHidden(true)
                Text(t("Khớp với đáp án mẫu.", "Matches the suggested answer."))
                    .accessibilityIdentifier("review.match")
            }
        } else {
            Text(t("Bạn đã nhập: ", "You entered: ") + answer)
            Text(t("Hãy so sánh với đáp án mẫu rồi tự chấm. Cách diễn đạt khác vẫn có thể đúng.",
                   "Compare with the sample and grade yourself. Other answers can also be valid."))
        }
    }

    @ViewBuilder private var listen: some View {
        let playing = player?.state == .playback
        Button {
            guard !playing else { player?.cancel(); return }
            let source = player ?? PronunciationPlayback(makeAudio())
            player = source
            source.play(PronunciationSample(text: card.front))
        } label: {
            Label(playing ? t("Dừng đọc", "Stop") : t("Nghe tiếng Anh", "Hear English"),
                  systemImage: playing ? "stop.fill" : "speaker.wave.2")
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("review.listen")
        if player?.error != nil {
            Text(t("Không đọc được. Kiểm tra giọng tiếng Anh trên máy rồi thử lại.",
                   "Playback failed. Check the English voice on this device and retry."))
                .font(.footnote)
        }
    }

    private func reset() {
        player?.cancel()
        focused = false
        checked = false
        revealed = false
        answer = ""
    }
}
#endif
