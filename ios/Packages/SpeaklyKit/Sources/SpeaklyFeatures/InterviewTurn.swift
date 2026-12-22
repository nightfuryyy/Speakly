#if os(iOS)
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// A reference, so a turn that is disappearing reads the choice just made, not an older copy.
final class InterviewLeave { var discarding = false }

struct InterviewTurn: View {
    @Environment(ReviewModel.self) private var reviewStore: ReviewModel?
    let run: InterviewRun
    let prompt: InterviewPrompt
    let english: Bool
    let autoRead: Bool
    let reviewer: (any InterviewReviewer)?
    let makeAudio: @MainActor (LearningCard) -> any PracticeAudio
    let advance: (String, Bool, InterviewReview?, Bool) -> Void
    let leave: InterviewLeave

    @State private var model: PracticeModel?
    @State private var draft = ""
    @State private var showHint = false
    private struct ReviewDestination: Equatable {
        let provider: String
        let settingsEpoch: UInt64
    }

    private struct ReviewApproval {
        let id = UUID()
        let destination: ReviewDestination
        let questionID: String
        let payload: InterviewRequest
    }

    @State private var approval: ReviewApproval?
    @State private var inFlightApproval: ReviewApproval?
    @State private var review: InterviewReview?
    @State private var failed = false
    @State private var request: Task<Void, Never>?
    @State private var token = UUID()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(StudyExitGuard.self) private var leaving: StudyExitGuard?
    @Environment(\.speaklyAISettingsEpoch) private var settingsEpoch
    @FocusState private var editing: Bool

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }
    private var reply: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canProceed: Bool { model?.mode == .idle && request == nil }
    private var destination: ReviewDestination? {
        reviewer.map { ReviewDestination(provider: $0.provider, settingsEpoch: settingsEpoch) }
    }
    private var reviewPayload: InterviewRequest? { try? run.request(reply).typedOnly }
    private var mayPreviewReview: Bool {
        scenePhase == .active && canProceed && destination != nil && reviewPayload != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Text(prompt.en).font(SpeaklyWeb.readingFont).lineSpacing(3)
                    .foregroundStyle(SpeaklyWeb.ink).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("interview.question")
                Text(prompt.vi).foregroundStyle(SpeaklyWeb.bodyText)
                    .accessibilityIdentifier("interview.translation")
            }
            .speaklyStudyCard()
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
                }.padding(12).background(SpeaklyWeb.goldSoft, in: RoundedRectangle(cornerRadius: SpeaklyWeb.cardRadius))
            }
            InterviewSTAR(english: english)
            // Keep keyboard completion on the answer itself. The software
            // keyboard toolbar can outlive the previous navigation item.
            if editing {
                Button {
                    editing = false
                } label: {
                    Text(t("Gõ xong", "Done typing")).frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityIdentifier("interview.answer.done")
            }
            TextField(t("Gõ câu trả lời hoặc ghi âm", "Type an answer or record"), text: $draft, axis: .vertical)
                .autocorrectionDisabled().lineLimit(2...8).focused($editing)
                .speaklyInput()
                .disabled(request != nil)
                .accessibilityIdentifier("interview.answer")
                .onChange(of: draft) { _, next in
                    if next.utf16.count > 4_096 { draft = InterviewProfile.clip(next, 4_096) }
                    // A real edit revokes approval; equivalent keyboard
                    // normalization does not dismiss a fresh preview.
                    if let approval, !matchesCurrentAnswer(approval) { self.approval = nil }
                    // Once an actual edit changes the disclosed request, reverting the words
                    // later cannot revive the response to the previous approval.
                    if let inFlightApproval, !matchesCurrentAnswer(inFlightApproval) { cancel() }
                    review = nil
                    failed = false
                }
            // This state is part of the same turn and keeps the draft's view
            // identity. Showing it does not present or dismiss a native modal
            // while the keyboard is resigning focus.
            if let approval {
                reviewConsent(approval)
            } else {
                if reviewer != nil { reviewPanel }
                if let model {
                    LearningControls(model: model, english: english, canRecord: true, deviceVoice: true,
                                     feedbackPrompt: .freeResponse)
                        .disabled(request != nil)
                }
                if reviewer == nil {
                    Text(t("Luyện ngoại tuyến. So sánh với gợi ý; chưa có dịch vụ AI nhận xét.",
                           "Offline practice. Compare with the example; AI review is not connected."))
                        .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                }
                navigation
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
            guard phase == .background else { return }
            cancel()
            model?.suspend()
        }
        .onChange(of: destination) { _, _ in
            cancel()
            review = nil
        }
        // A tab switch pauses tools and clears any sending permission but
        // does not discard text or a completed take. Changing questionID or
        // confirming Leave destroys this view's private, session-only state.
        .onDisappear {
            cancel()
            if leave.discarding || leaving?.discarding == true { model?.interrupt() } else { model?.suspend() }
            editing = false
        }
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
            .buttonStyle(SpeaklyPrimaryButtonStyle()).accessibilityIdentifier("interview.next")
        }
        .disabled(!canProceed)
    }

    private var reviewPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            if request == nil {
                Text(t("AI chỉ góp ý câu bạn gõ, không chấm giọng nói.",
                       "AI reviews only the typed answer, not your voice.")).font(.footnote)
                Button(t("Nhận xét câu đã gõ", "Review typed answer")) { previewReview() }
                    .accessibilityIdentifier("interview.review")
                    .disabled(!mayPreviewReview)
                    .buttonStyle(SpeaklySecondaryButtonStyle()).controlSize(.large)
            } else {
                ProgressView(t("Đang nhận xét…", "Reviewing…"))
                Button(t("Hủy yêu cầu", "Cancel request")) { cancel() }.buttonStyle(SpeaklyLinkButtonStyle())
            }
            if let review {
                if !review.content.isEmpty { Text(review.content) }
                if !review.usage.isEmpty { Text(review.usage) }
                if !review.suggestion.isEmpty { Text(review.suggestion) }
                if run.followUp == nil, review.followUp != nil {
                    Button(t("Trả lời câu hỏi thêm", "Answer follow-up")) {
                        advance(reply, model?.hasTake ?? false, review, true)
                    }
                    .buttonStyle(SpeaklySecondaryButtonStyle()).controlSize(.large).disabled(!canProceed)
                    .accessibilityIdentifier("interview.review.followup")
                }
            }
            if failed {
                Text(t("Chưa nhận được góp ý hợp lệ. Câu trả lời vẫn còn ở đây.",
                       "No valid review received. Your answer is still here."))
            }
        }
    }

    private func previewReview() {
        guard mayPreviewReview, let destination, let payload = reviewPayload else { return }
        editing = false
        approval = ReviewApproval(destination: destination, questionID: run.questionID, payload: payload)
    }

    private func reviewConsent(_ item: ReviewApproval) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(t("Xác nhận gửi nhận xét", "Confirm typed review"))
                .font(.headline).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("interview.review.confirmation")
            Button {
                approval = nil
            } label: {
                Text(t("Không gửi", "Do not send")).frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("interview.review.cancel")
            disclosureText(t("Nơi nhận", "Recipient"), item.destination.provider, identifier: "interview.review.recipient")
            disclosureText(t("Câu hỏi hiện tại", "Current question"), item.payload.question,
                           identifier: "interview.review.disclosed.question")
            disclosureText(t("Câu trả lời đã gõ", "Typed answer"), item.payload.answer,
                           identifier: "interview.review.disclosed.answer")
            Text(t("Không gửi hồ sơ, lượt trước hay âm thanh. Hãy bỏ thông tin riêng tư trước khi gửi.",
                   "No profile, previous turn or audio is sent. Remove private details before sending."))
                .font(.footnote)
            Button {
                assess(item)
            } label: {
                Text(t("Gửi để nhận xét", "Send for review"))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(SpeaklyPrimaryButtonStyle())
            .accessibilityIdentifier("interview.review.send")
            .disabled(!canProceed || scenePhase != .active || !matchesCurrentAnswer(item))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .speaklyPanel()
    }

    private func disclosureText(_ title: String, _ value: String, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption)
            Text(verbatim: value).privacySensitive()
                .accessibilityIdentifier(identifier)
        }
    }

    private func matchesCurrentAnswer(_ item: ReviewApproval) -> Bool {
        guard item.destination == destination, item.questionID == run.questionID,
              let current = try? run.request(reply).typedOnly else { return false }
        return item.payload.question == current.question && item.payload.answer == current.answer
    }

    private func cancel() {
        approval = nil
        inFlightApproval = nil
        token = UUID()
        request?.cancel()
        request = nil
    }

    private func assess(_ item: ReviewApproval) {
        guard approval?.id == item.id, scenePhase == .active, canProceed,
              matchesCurrentAnswer(item), let reviewer else {
            approval = nil
            return
        }
        approval = nil
        inFlightApproval = item
        let ticket = UUID()
        token = ticket
        failed = false
        review = nil
        request = Task { @MainActor in
            defer {
                if token == ticket { request = nil; inFlightApproval = nil }
            }
            do {
                try Task.checkCancellation()
                let output = try await reviewer.assess(item.payload)
                guard !Task.isCancelled, token == ticket, scenePhase != .background,
                      matchesCurrentAnswer(item) else { return }
                review = try InterviewReview.decode(output)
                announceResult(t("Đã có góp ý cho câu trả lời.", "Feedback on your answer is ready."))
            } catch {
                guard !Task.isCancelled, token == ticket, scenePhase != .background,
                      matchesCurrentAnswer(item) else { return }
                failed = true
                announceResult(t("Chưa nhận được góp ý hợp lệ.", "No valid review received."))
            }
        }
    }
}
#endif
