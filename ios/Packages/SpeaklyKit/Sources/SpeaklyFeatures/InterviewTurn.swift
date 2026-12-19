#if os(iOS)
import Foundation
import SpeaklyCore
import SwiftUI

struct InterviewTurn: View {
    @Environment(ReviewModel.self) private var reviewStore: ReviewModel?
    let run: InterviewRun
    let prompt: InterviewPrompt
    let english: Bool
    let autoRead: Bool
    let reviewer: (any InterviewReviewer)?
    let makeAudio: @MainActor (LearningCard) -> any PracticeAudio
    let advance: (String, Bool, InterviewReview?, Bool) -> Void

    @State private var model: PracticeModel?
    @State private var draft = ""
    @State private var showHint = false
    @State private var confirmation = false
    @State private var confirmedText: String?
    @State private var review: InterviewReview?
    @State private var failed = false
    @State private var request: Task<Void, Never>?
    @State private var token = UUID()
    @Environment(\.scenePhase) private var scenePhase
    @FocusState private var editing: Bool

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }
    private var reply: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canProceed: Bool { model?.mode == .idle && request == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(prompt.en).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("interview.question")
            Text(prompt.vi).accessibilityIdentifier("interview.translation")
            Button { showHint.toggle() } label: {
                HStack {
                    Text(t("Gợi ý trả lời", "Answer strategy"))
                    Spacer()
                    Image(systemName: showHint ? "chevron.up" : "chevron.down")
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("interview.reveal")
            .accessibilityValue(showHint ? t("Đã mở", "Expanded") : t("Đã thu", "Collapsed"))
            if showHint {
                VStack(alignment: .leading, spacing: 10) {
                    Text(english ? (prompt.tipEN ?? prompt.tip) : prompt.tip)
                        .accessibilityIdentifier("interview.hint")
                    if let example = prompt.example {
                        Text(t("Ví dụ", "Example")).font(.headline)
                        Text(example)
                    }
                }.padding(.vertical, 10)
            }
            InterviewSTAR(english: english)
            TextField(t("Gõ câu trả lời hoặc ghi âm", "Type an answer or record"), text: $draft, axis: .vertical)
                .autocorrectionDisabled().lineLimit(2...8).focused($editing)
                .textFieldStyle(.roundedBorder)
                .disabled(request != nil)
                .accessibilityIdentifier("interview.answer")
                .onChange(of: draft) { _, next in
                    if next.utf16.count > 4_096 { draft = InterviewProfile.clip(next, 4_096) }
                    confirmedText = nil
                    confirmation = false
                    review = nil
                    failed = false
                }
            if let reviewer { reviewPanel(reviewer) }
            if let model {
                LearningControls(model: model, english: english, canRecord: true, deviceVoice: true,
                                 feedbackPrompt: .freeResponse)
                    .disabled(request != nil)
            }
            if reviewer == nil {
                Text(t("Luyện ngoại tuyến. So sánh với gợi ý; chưa có dịch vụ AI nhận xét.",
                       "Offline practice. Compare with the example; AI review is not connected."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            navigation
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(t("Xong", "Done")) { editing = false }
            }
        }
        .task {
            guard model == nil else { return }
            let card = prompt.card(id: run.questionID)
            let progress = reviewStore
            let player = PracticeModel(store: LearningPromptStore(card: card), audio: makeAudio(card), window: .longAnswer,
                                       onCompletedTurn: { _ in progress?.change(.practice(nil, SpeakingStats.localDay(Date()))) })
            model = player
            await player.load()
            if !Task.isCancelled && autoRead && !run.entries.isEmpty && scenePhase == .active {
                player.play(own: false, pace: reviewStore?.page?.pace ?? .normal)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { cancel() }
            if phase == .background || (phase == .inactive && model?.mode != .requesting && model?.mode != .idle) {
                model?.interrupt()
            }
        }
        .onChange(of: reviewer?.provider) { _, _ in cancel(); review = nil; confirmation = false }
        // A tab switch pauses tools and clears any sending permission but
        // does not discard text or a completed take. Changing questionID or
        // confirming Leave destroys this view's private, session-only state.
        .onDisappear { cancel(); model?.interrupt(); editing = false }
    }

    private var navigation: some View {
        let title: String
        if reply.isEmpty && model?.hasTake != true { title = t("Bỏ qua câu này", "Skip this question") }
        else if run.index + 1 == run.questions.count { title = t("Xem tổng kết", "View summary") }
        else { title = t("Câu tiếp theo", "Next question") }
        return VStack(spacing: 12) {
            Button { advance(reply, model?.hasTake ?? false, review, false) } label: {
                Text(title).font(.headline).frame(maxWidth: .infinity, minHeight: 38)
            }
            .buttonStyle(.borderedProminent).accessibilityIdentifier("interview.next")
        }
        .disabled(!canProceed)
    }

    private func reviewPanel(_ reviewer: any InterviewReviewer) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if request == nil {
                Text(t("AI chỉ góp ý câu bạn gõ, không chấm giọng nói.",
                       "AI reviews only the typed answer, not your voice.")).font(.footnote)
                Button(t("Nhận xét câu đã gõ", "Review typed answer")) {
                    editing = false
                    confirmedText = reply
                    confirmation = true
                }
                    .accessibilityIdentifier("interview.review")
                    .disabled(reply.isEmpty || !canProceed)
                    .buttonStyle(.bordered).controlSize(.large)
            } else {
                ProgressView(t("Đang nhận xét…", "Reviewing…"))
                Button(t("Hủy yêu cầu", "Cancel request")) { cancel() }.frame(minHeight: 44)
            }
            if let review {
                if !review.content.isEmpty { Text(review.content) }
                if !review.usage.isEmpty { Text(review.usage) }
                if !review.suggestion.isEmpty { Text(review.suggestion) }
                if run.followUp == nil, review.followUp != nil {
                    Button(t("Trả lời câu hỏi thêm", "Answer follow-up")) {
                        advance(reply, model?.hasTake ?? false, review, true)
                    }
                    .buttonStyle(.bordered).controlSize(.large).disabled(!canProceed)
                    .accessibilityIdentifier("interview.review.followup")
                }
            }
            if failed {
                Text(t("Chưa nhận được góp ý hợp lệ. Câu trả lời vẫn còn ở đây.",
                       "No valid review received. Your answer is still here."))
            }
        }
        .confirmationDialog(t("Gửi phần văn bản tới ", "Send text to ") + reviewer.provider + "?",
                            isPresented: $confirmation, titleVisibility: .visible) {
            Button(t("Gửi để nhận xét", "Send for review")) { assess(reviewer) }
                .accessibilityIdentifier("interview.review.send")
            Button(t("Không gửi", "Do not send"), role: .cancel) { confirmedText = nil }
        } message: {
            Text(t("Chỉ gửi câu hỏi hiện tại và câu trả lời đã gõ. Không gửi hồ sơ, lượt trước hay âm thanh. Hãy bỏ thông tin riêng tư khỏi câu trả lời.",
                   "Only the current question and typed answer are sent. No profile, previous turn or audio. Remove private details before sending."))
        }
    }

    private func cancel() {
        confirmation = false
        confirmedText = nil
        token = UUID()
        request?.cancel()
        request = nil
    }

    private func assess(_ reviewer: any InterviewReviewer) {
        guard scenePhase == .active, canProceed, confirmedText == reply,
              let payload = try? run.request(reply).typedOnly else { failed = true; return }
        confirmedText = nil
        let ticket = UUID()
        token = ticket
        failed = false
        review = nil
        request = Task { @MainActor in
            defer { if token == ticket { request = nil } }
            do {
                try Task.checkCancellation()
                let output = try await reviewer.assess(payload)
                guard !Task.isCancelled, token == ticket else { return }
                review = try InterviewReview.decode(output)
            } catch {
                guard !Task.isCancelled, token == ticket else { return }
                failed = true
            }
        }
    }
}
#endif
