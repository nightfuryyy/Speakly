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
    var dictation: (any SpeechDictation)? = nil
    @ViewBuilder let grades: () -> Grades

    @State private var answer = ""
    @State private var checked = false
    @State private var revealed = false
    @State private var listening = false
    @State private var dictationHint: String?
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
                Button(t("Xem đáp án", "Reveal answer")) { stopListening(); focused = false; revealed = true }
                    .buttonStyle(SpeaklySecondaryButtonStyle())
                    .accessibilityIdentifier("review.reveal")
            }
        }
        .buttonStyle(.borderless)
        .keepScreenAwake(listening)
        // Editing by hand wins over words the recognizer is still finishing.
        .onChange(of: focused) { _, typing in if typing { stopListening() } }
        .onChange(of: reverse) { reset() }
        .onChange(of: recall) { reset() }
        .onChange(of: card) { reset() }
        // Hide a revealed answer after leaving the app, but never an answer still being typed.
        .onChange(of: phase) { _, new in
            guard new == .background else { return }
            if revealed { reset() } else { player?.cancel(); stopListening() }
        }
        .onDisappear { player?.cancel(); stopListening() }
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    private var entry: some View {
        // Keep the check action beside the text field when the keyboard
        // shrinks the list. At accessibility sizes use two unconstrained rows.
        // With a microphone button the field would be too narrow, so Check gets its own row.
        let speaking = reverse && dictation != nil
        let layout = typeSize.isAccessibilitySize || speaking
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        return VStack(alignment: .leading, spacing: 8) {
            layout {
                HStack(alignment: .center, spacing: 8) {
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
                    if reverse, let dictation {
                        Button { toggleVoiceRecall(dictation) } label: {
                            Image(systemName: listening ? "stop.circle.fill" : "mic")
                                .font(.headline)
                                .foregroundStyle(listening ? SpeaklyWeb.danger : SpeaklyWeb.accentDark)
                                .frame(minWidth: 44, minHeight: 44)
                                .background(SpeaklyWeb.accentSoft,
                                            in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(listening ? t("Dừng nói đáp án", "Stop voice recall")
                                                      : t("Nói đáp án", "Speak answer"))
                        .accessibilityIdentifier("review.voiceRecall")
                    }
                }
                Button(t("Kiểm tra", "Check")) {
                    stopListening()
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
            if listening {
                Label(t("Đang nghe đáp án tiếng Anh… chạm lại để dừng.",
                        "Listening for your English answer… tap again to stop."), systemImage: "waveform")
                    .font(.footnote).foregroundStyle(SpeaklyWeb.accentDark)
                    .accessibilityIdentifier("review.voiceRecall.listening")
            } else if let dictationHint {
                Text(dictationHint).font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                    .accessibilityIdentifier("review.voiceRecall.hint")
            }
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

    private func toggleVoiceRecall(_ dictation: any SpeechDictation) {
        if listening {
            dictation.finish()
            return
        }
        player?.cancel()
        dictationHint = nil
        focused = false
        listening = true
        // Speaking continues what is already typed; it never replaces it.
        let base = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        func fill(_ spoken: String) { answer = String((base.isEmpty ? spoken : base + " " + spoken).prefix(800)) }
        Task { @MainActor in
            do {
                try await dictation.start(onEvent: { event in
                    switch event {
                    case .partial(let text):
                        fill(text)
                    case .final(let text):
                        if text.isEmpty {
                            dictationHint = t("Chưa nghe rõ. Thử nói gần micrô hơn, hoặc gõ đáp án.",
                                              "Didn’t catch that. Speak closer to the microphone, or type.")
                        } else { fill(text) }
                        listening = false
                    case .interrupted:
                        listening = false
                        dictationHint = t("Đã tạm dừng do âm thanh bị gián đoạn. Bạn có thể sửa hoặc nói lại.",
                                          "Stopped by an audio interruption. You can edit or speak again.")
                    case .cancelled:
                        listening = false
                    case .failed:
                        listening = false
                        dictationHint = t("Chưa nhận dạng được lúc này. Thử lại hoặc gõ đáp án.",
                                          "Recognition didn’t work this time. Try again, or type.")
                    }
                })
            } catch is CancellationError {
                listening = false
            } catch {
                listening = false
                dictationHint = (error as? SpeechDictationError) == .permission
                    ? t("Hãy bật Micrô và Nhận dạng giọng nói trong Cài đặt iOS.",
                        "Allow Microphone and Speech Recognition in iOS Settings.")
                    : t("Chưa nhận dạng được tiếng Anh trên máy. Bạn có thể gõ đáp án.",
                        "On-device English speech isn’t available right now. You can type instead.")
            }
        }
    }

    private func stopListening() {
        guard listening else { return }
        listening = false
        dictation?.stop()
    }

    private func reset() {
        player?.cancel()
        stopListening()
        dictationHint = nil
        focused = false
        checked = false
        revealed = false
        answer = ""
    }
}
#endif
