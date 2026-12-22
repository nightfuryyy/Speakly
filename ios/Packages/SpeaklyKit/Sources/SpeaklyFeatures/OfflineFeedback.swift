#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// Local Speech and cloud review are separate, differently authorized actions.
struct OfflineFeedback: View {
    let prompt: LocalFeedbackPrompt
    let model: PracticeModel
    let english: Bool
    let session: (any AIClient)?
    var suppressAutomatic = false
    @AppStorage("speakly.readAlong.auto") private var autoReadAlong = false
    @Environment(ReviewModel.self) private var review: ReviewModel?
    @State private var card: ReviewCard?
    @State private var cloud = RecordingRequestState()
    @State private var allEdits = false
    @Environment(\.scenePhase) private var phase
    @FocusState private var focus: Bool

    private var state: LocalTakeFeedback { model.localFeedback }
    private var ready: Bool { model.mode == .idle && model.shareableTakeID != nil }
    private var freshIdleTake: UUID? { ready ? model.shareableTakeID : nil }
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.shareableTakeID != nil {
                quickControl
            }
            // Word-by-word comparison follows a take; before that it is only clutter.
            if model.shareableTakeID != nil || (prompt.reference != nil && (model.hasTake || state.expanded)) {
                Button {
                    state.expanded.toggle()
                    if !state.expanded { state.cancel(); focus = false }
                } label: {
                    Label(prompt.reference != nil ? t("Đối chiếu từng từ", "Compare word by word")
                                                  : t("Lời bạn vừa nói", "What you said"),
                          systemImage: state.expanded ? "chevron.up" : "chevron.down")
                        .frame(minHeight: 44)
                }
                .accessibilityValue(state.expanded ? t("Đã mở", "Expanded") : t("Đã thu", "Collapsed"))
                .accessibilityIdentifier("compare.section")
            }
            if state.expanded {
                panel
            } else if let reference = prompt.reference, model.hasTake, !model.importedTake, model.mode == .idle, let session {
                if model.onlineReviewEligible, let takeID = model.shareableTakeID {
                    AIRecordingReviewView(english: english, session: session, target: reference,
                                          model: model, takeID: takeID, state: cloud)
                        .id(takeID)
                } else {
                    Text(t("Đây là lượt trước. Ghi lại nếu muốn gửi nhận xét.",
                           "This is your previous take. Record again to send it for feedback."))
                        .font(.footnote)
                        .accessibilityIdentifier("recording.prior")
                }
            }
        }
        .sheet(item: $card) { item in
            if let review { ReviewEditor(model: review, card: item, english: english) }
        }
        .onChange(of: autoReadAlong) { _, enabled in
            if !enabled { state.setAutomatic(false) }
        }
        .onDisappear { state.leave(); cloud.stop() }
        .onChange(of: model.onlineReviewEligible) { _, allowed in
            if !allowed { cloud.stop(clearResult: true) }
        }
        .onChange(of: model.shareableTakeID) { _, _ in cloud.stop(clearResult: true); allEdits = false }
        .onChange(of: prompt) { _, _ in state.resetPrompt(); cloud.stop(clearResult: true) }
        .onChange(of: freshIdleTake) { _, take in
            if take != nil, phase == .active, !suppressAutomatic {
                state.transcribe(model, prompt: prompt, automatically: true,
                                 readAlongPreference: autoReadAlong)
            } else if take == nil { state.cancel() }
        }
        .onChange(of: suppressAutomatic) { _, next in if next && state.automaticRead { state.cancel() } }
        .onChange(of: phase) { _, next in if next == .background { state.leave() } }
    }

    @ViewBuilder private var quickControl: some View {
        if state.reading {
            HStack {
                ProgressView()
                Button(t("Hủy chép lời", "Cancel transcription")) { state.cancel() }
                    .buttonStyle(SpeaklyLinkButtonStyle()).accessibilityIdentifier("compare.cancel")
            }
        } else if state.draft.isEmpty {
            Button {
                focus = false
                state.transcribe(model, prompt: prompt)
            } label: {
                Label(prompt.reference == nil ? t("Chép lời trên máy", "Transcribe on device")
                                               : t("Chép và đối chiếu trên máy", "Transcribe and compare on device"),
                      systemImage: "text.bubble")
                    .frame(minHeight: 44)
            }
            .buttonStyle(SpeaklyPrimaryButtonStyle()).tint(SpeaklyWeb.brandFill).disabled(!ready)
            .accessibilityIdentifier("compare.transcribe")
        } else if !state.expanded {
            Button(t("Xem lại bản chép", "View transcript")) { state.expanded = true }
                .buttonStyle(SpeaklyLinkButtonStyle()).accessibilityIdentifier("compare.reopen")
        }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(prompt.reference == nil
                 ? t("Câu trả lời tự do, không chấm %. Bạn có thể sửa bản chép.",
                     "Your own answer, no percentage. You can edit the transcript.")
                 : t("Máy có thể nghe nhầm, không phải điểm phát âm.",
                     "Recognition can mishear; this is not a pronunciation score."))
                .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
            if model.maxRecordingSeconds > 45 {
                Text(t("Bản dài hơn 45 giây được chép thành hai đoạn.",
                       "Takes over 45 seconds are transcribed in two parts."))
                    .font(.footnote).accessibilityIdentifier("compare.limit")
            }
            if let notice = state.notice {
                Text(message(notice)).accessibilityIdentifier("compare.notice")
                if notice == .permission {
                    OpenAppSettingsButton(english: english, identifier: "compare.notice.settings")
                }
            }
            if let result = state.comparison {
                summary(result)
                marked(result)
            }
            TextField(t("Lời bạn vừa nói", "What you said"), text: Binding(get: { state.draft }, set: { state.edit($0) }),
                      axis: .vertical)
                .speaklyInput().lineLimit(1...6)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .focused($focus).disabled(state.reading)
                .accessibilityIdentifier("compare.draft")
            HStack {
                if prompt.reference != nil {
                    Button(t("Đối chiếu", "Compare")) { focus = false; state.check(prompt) }
                        .disabled(state.draft.isEmpty || state.reading || state.notice == .textLimit)
                        .accessibilityIdentifier("compare.check")
                }
                if !state.draft.isEmpty {
                    Button(t("Xóa", "Clear")) { state.edit(""); allEdits = false }
                        .disabled(state.reading).accessibilityIdentifier("compare.clear")
                }
            }
            .buttonStyle(SpeaklySecondaryButtonStyle())
            if let value = state.comparison { differences(value) }
            if !model.importedTake, let session, let take = model.shareableTakeID, !state.draft.isEmpty, ready {
                TranscriptCoach(session: session, english: english)
                    .id(take)
            }
            if state.canOfferAutomatic && !(autoReadAlong && prompt.reference != nil) {
                Toggle(t("Tự chép lần ghi sau của câu này", "Auto-transcribe later takes of this prompt"),
                       isOn: Binding(get: { state.automatic }, set: { state.setAutomatic($0) }))
                    .accessibilityIdentifier("compare.automatic")
            }
        }
        .padding(.top, 4)
        .font(.callout)
    }

    private func summary(_ result: MediaDictation) -> some View {
        let count = "\(result.matchedWordCount)/\(result.referenceWordCount)"
        let missing = result.edits.filter { $0.kind == .missing }.count
        let wrong = result.edits.filter { $0.kind == .wrong }.count
        let extra = result.edits.filter { $0.kind == .extra }.count
        return VStack(alignment: .leading, spacing: 8) {
            Text(t("Bản chép khớp \(count) từ · \(result.score)%", "Transcript match: \(count) words · \(result.score)%"))
                .font(.headline).accessibilityIdentifier("compare.score")
            ProgressView(value: Double(result.score), total: 100)
                .tint(SpeaklyWeb.accentDark).accessibilityHidden(true)
            if missing + wrong + extra > 0 {
                Text(t("Thiếu \(missing) · Khác \(wrong) · Thừa \(extra)",
                       "Missing \(missing) · Different \(wrong) · Extra \(extra)"))
                    .font(.subheadline).accessibilityIdentifier("compare.counts")
            }
            if state.edited {
                Label(t("Tính theo chữ bạn nhập", "Based on your edited text"), systemImage: "pencil")
                    .font(.footnote)
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(SpeaklyWeb.accentSoft, in: RoundedRectangle(cornerRadius: 12))
    }

    /// The sentence with the words to fix underlined where they stand. Listening stays on the
    /// full-size buttons below.
    @ViewBuilder private func marked(_ result: MediaDictation) -> some View {
        let words = result.edits.filter { $0.referenceIndex != nil }
        let missed = words.filter { $0.kind != .correct }.compactMap(\.expected)
        if !missed.isEmpty {
            words.reduce(Text(verbatim: "")) { line, edit in
                let word = Text(verbatim: edit.expected ?? "")
                let styled = edit.kind == .correct ? word.foregroundStyle(SpeaklyWeb.ink)
                    : word.foregroundStyle(SpeaklyWeb.danger).fontWeight(.semibold).underline()
                return line + styled + Text(verbatim: " ")
            }
            .font(SpeaklyWeb.readingFont)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(t("Từ cần luyện: ", "Words to practise: ") + missed.joined(separator: ", "))
            .accessibilityIdentifier("compare.marked")
        }
    }

    @ViewBuilder private func differences(_ result: MediaDictation) -> some View {
        let edits = result.corrections
        if edits.isEmpty {
            Label(t("Khớp với câu mẫu.", "Matches the reference."), systemImage: "checkmark.circle")
                .accessibilityIdentifier("compare.match")
        } else {
            ForEach(0..<(allEdits ? edits.count : min(24, edits.count)), id: \.self) { i in
                let edit = edits[i]
                switch edit.kind {
                case .missing:
                    Label(t("Còn thiếu: ", "Missing: ") + (edit.expected ?? ""), systemImage: "plus.circle")
                case .extra:
                    Label(t("Từ thừa: ", "Extra: ") + (edit.actual ?? ""), systemImage: "minus.circle")
                case .wrong:
                    Label((edit.actual ?? "") + " → " + (edit.expected ?? ""), systemImage: "arrow.triangle.2.circlepath")
                case .correct: EmptyView()
                }
            }
            if let line = model.practice?.current, prompt.reference == line.english,
               model.wordPlaybackAvailable {
                correctionActions(edits, line: line)
            }
            if edits.count > 24 {
                Button(allEdits ? t("Thu gọn", "Show fewer") : t("Xem tất cả \(edits.count) chỗ cần sửa", "Show all \(edits.count) corrections")) {
                    allEdits.toggle()
                }.buttonStyle(SpeaklyLinkButtonStyle())
            }
        }
    }

    /// A missed word is worth hearing slowly, unless the learner already picked something slower.
    private var slowPace: SamplePace { review?.page?.pace == .half ? .half : .relaxed }

    // Only play a word from the lesson. Never persist a learner's transcription in a card.
    private func correctionActions(_ edits: [MediaDictation.Edit], line: Prompt) -> some View {
        let tokens = PracticeWordToken.inSentence(line.english)
        // Scoring splits "T-shirt" and counts numbers, so map its words back to whole tokens.
        let owners = tokens.indices.flatMap { i in
            Array(repeating: i, count: MediaDictation.wordCount(tokens[i].display))
        }
        var seen = Set<Int>()
        let positions = edits.compactMap(\.referenceIndex)
            .filter(owners.indices.contains).map { owners[$0] }
            .filter { tokens[$0].spoken != nil && seen.insert($0).inserted }
        return ForEach(Array(positions.prefix(5)), id: \.self) { i in
            let word = tokens[i].spoken ?? ""
            HStack {
                Button {
                    if model.playingWordIndex == i { model.stopPlayback() }
                    else { model.playWord(at: i, pace: slowPace) }
                } label: {
                    Label(word, systemImage: model.playingWordIndex == i ? "stop.fill" : "speaker.wave.2")
                        .frame(minHeight: 44)
                }
                .disabled(model.mode != .idle && model.playingWordIndex != i)
                .accessibilityIdentifier("compare.listen.\(i)")
                Spacer()
                if review != nil {
                    Button {
                        card = ReviewCard(id: UUID().uuidString.lowercased(), front: word, back: "",
                                          example: line.english, source: line.id)
                    } label: {
                        Image(systemName: "rectangle.stack.badge.plus").frame(width: 44, height: 44)
                    }
                    .disabled(!ready)
                    .accessibilityLabel(t("Tạo thẻ cho \(word)", "Make a card for \(word)"))
                    .accessibilityIdentifier("compare.card.\(i)")
                }
            }
            .foregroundStyle(SpeaklyWeb.accentDark)
        }
    }

    private func message(_ notice: LocalTakeFeedback.Notice) -> String {
        switch notice {
        case .permission: t("Chưa có quyền nhận dạng giọng nói. Bấm nút chép để cấp quyền hoặc bật trong Cài đặt. Bạn vẫn có thể tự gõ.",
                             "No speech recognition permission yet. Tap Transcribe to allow it, or turn it on in Settings. You can still type.")
        case .noWords: t("Chưa nhận được từ nào. Hãy ghi lại hoặc tự gõ.", "No words detected. Record again or type what you said.")
        case .timeout: t("Chép lời quá lâu. Hãy thử lại hoặc tự gõ.", "Transcription timed out. Try again or type.")
        case .tooLong: t("Bản thu vượt thời lượng hỗ trợ. Hãy nghe và gõ, hoặc ghi lại đoạn ngắn hơn.", "This take exceeds the supported duration. Listen and type, or record a shorter take.")
        case .textLimit: t("Bản chép tối đa 1.800 ký tự.", "Use up to 1,800 characters in the transcript.")
        case .comparisonLimit: t("Đoạn này vượt giới hạn so từng từ. Bản chép vẫn còn để bạn tự đối chiếu.", "This passage exceeds the word-comparison limit. Your transcript is still here for manual review.")
        case .unavailable: t("Không chép được tiếng Anh (Mỹ) trên máy. Hãy nghe và gõ lại. Không gửi bản ghi lên mạng.",
                             "On-device US English recognition is unavailable. Listen and type. No recording was uploaded.")
        }
    }
}
#endif
