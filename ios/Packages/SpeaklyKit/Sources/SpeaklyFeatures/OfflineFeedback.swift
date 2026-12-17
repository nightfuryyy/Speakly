#if os(iOS)
import SpeaklyCore
import SwiftUI

/// Comparing text and giving feedback on pronunciation are distinct actions.
/// The draft is view-local and does not enter backups, statistics or AI prompts.
struct OfflineFeedback: View {
    let reference: String
    let model: PracticeModel
    let english: Bool
    let session: (any AIClient)?
    @State private var draft = ""
    @State private var cloud = RecordingRequestState()
    @State private var edits: [MediaDictation.Edit]?
    @State private var notice: String?
    @State private var open = false
    @State private var reading: Task<Void, Never>?
    @State private var version = UUID()
    @Environment(\.scenePhase) private var phase
    @FocusState private var focus: Bool

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                open.toggle()
            } label: {
                Label(t("Đối chiếu từng từ", "Compare word by word"),
                      systemImage: open ? "chevron.up" : "chevron.down")
                    .frame(minHeight: 44)
            }
            .accessibilityValue(open ? t("Đã mở", "Expanded") : t("Đã thu", "Collapsed"))
            .accessibilityIdentifier("compare.section")
            if open {
                panel
            } else if model.hasTake, model.mode == .idle, reading == nil, let session {
                if let takeID = model.shareableTakeID {
                    AIRecordingReviewView(english: english, session: session, target: reference,
                                          model: model, takeID: takeID, state: cloud)
                        .id(takeID)
                } else {
                    Text(t("Bản phát lại là lượt trước, chỉ nghe trên máy. Hãy ghi lại trước khi gửi.",
                           "Playback uses your previous take, locally only. Record again before sending."))
                        .font(.footnote)
                        .accessibilityIdentifier("recording.prior")
                }
            }
        }
        .onDisappear { cancel(); cloud.stop() }
        .onChange(of: model.shareableTakeID) { _, _ in cloud.stop(clearResult: true) }
        .onChange(of: reference) { _, _ in cloud.stop(clearResult: true) }
        .onChange(of: open) { _, showing in if !showing { cancel() } }
        .onChange(of: model.mode) { _, mode in if mode != .idle { cancel() } }
        .onChange(of: phase) { _, value in if value == .background { cancel() } }
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(t("Nghe lại và gõ lời vừa nói. Chỉ so sánh chữ, không chấm phát âm.",
                   "Listen back and type what you said. This checks words, not pronunciation."))
            if model.hasTake {
                Text(t("Hoặc dùng nhận dạng tiếng Anh trên máy. Kết quả có thể sai; hãy kiểm tra và sửa trước khi đối chiếu.",
                       "Or use on-device English recognition. Review and edit any errors before comparing."))
                if reading == nil {
                    Button(t("Chép bản ghi trên máy", "Transcribe on device")) { read() }
                        .disabled(model.mode != .idle || !draft.isEmpty)
                        .accessibilityIdentifier("compare.transcribe")
                } else {
                    HStack {
                        ProgressView()
                        Button(t("Hủy chép lời", "Cancel transcription")) { cancel() }
                    }
                }
            }
            TextField(t("Lời bạn vừa nói", "What you said"), text: $draft, axis: .vertical)
                .textFieldStyle(.roundedBorder).lineLimit(2...6)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .focused($focus)
                .disabled(reading != nil)
                .accessibilityIdentifier("compare.draft")
                .onChange(of: draft) { _, _ in
                    edits = nil
                    notice = nil
                }
            HStack {
                Button(t("Đối chiếu", "Compare")) {
                    focus = false
                    do {
                        edits = try LocalComparison.compare(reference: reference, draft: draft)
                    } catch {
                        notice = t("Nhập từ tiếng Anh, tối đa 800 ký tự.", "Type English words, up to 800 characters.")
                    }
                }
                .disabled(draft.isEmpty || reading != nil)
                .accessibilityIdentifier("compare.check")
                if !draft.isEmpty {
                    Button(t("Xóa", "Clear")) { draft = "" }
                }
            }
            .buttonStyle(.bordered)
            if let notice {
                Text(notice).accessibilityIdentifier("compare.notice")
            }
            if let edits {
                comparison(edits)
            }
        }
        .padding(.top, 12)
        .font(.callout)
    }

    @ViewBuilder
    private func comparison(_ edits: [MediaDictation.Edit]) -> some View {
        if edits.allSatisfy({ $0.kind == .correct }) {
            Label(t("Khớp với câu mẫu.", "Matches the reference."), systemImage: "checkmark.circle")
                .accessibilityIdentifier("compare.match")
        } else {
            ForEach(edits.indices, id: \.self) { i in
                let edit = edits[i]
                switch edit.kind {
                case .missing:
                    Label(t("Còn thiếu: ", "Missing: ") + (edit.expected ?? ""), systemImage: "plus.circle")
                case .extra:
                    Label(t("Từ thừa: ", "Extra: ") + (edit.actual ?? ""), systemImage: "minus.circle")
                case .wrong:
                    Label((edit.actual ?? "") + " → " + (edit.expected ?? ""), systemImage: "arrow.triangle.2.circlepath")
                case .correct:
                    EmptyView()
                }
            }
        }
    }

    private func read() {
        guard reading == nil, draft.isEmpty, model.hasTake else { return }
        focus = false
        notice = nil
        let token = UUID()
        version = token
        reading = Task { @MainActor in
            defer { if version == token { reading = nil } }
            do {
                let result = try await model.localTranscript()
                try Task.checkCancellation()
                if token == version && draft.isEmpty { draft = result }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, version == token else { return }
                if (error as? LocalTranscriptError) == .permission {
                    notice = t("Chưa có quyền nhận dạng lời nói. Bạn vẫn có thể nghe lại và gõ.",
                               "Speech permission unavailable. You can still play back and type.")
                } else {
                    notice = t("Không chép được trên máy. Hãy nghe và gõ lại. Không gửi bản ghi lên mạng.",
                               "On-device transcription unavailable. Listen and type. No recording uploaded.")
                }
            }
        }
    }

    private func cancel() {
        version = UUID()
        reading?.cancel()
        reading = nil
    }
}
#endif
