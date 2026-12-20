#if os(iOS)
import Observation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

private nonisolated struct AISettingsEpoch: EnvironmentKey {
    static let defaultValue: UInt64 = 0
}

public extension EnvironmentValues {
    nonisolated var speaklyAISettingsEpoch: UInt64 {
        get { self[AISettingsEpoch.self] }
        set { self[AISettingsEpoch.self] = newValue }
    }
}

/// Mount only under an idle recorder and key the view by sentence *and* take.
/// Reading a take is deferred until the final positive user action.
struct AIRecordingReviewView: View {
    private let english: Bool
    private let session: any AIClient
    private let target: String
    private let model: PracticeModel
    private let takeID: UUID
    @Environment(\.speaklyAISettingsEpoch) private var settingsEpoch
    @Environment(\.scenePhase) private var phase
    private let state: RecordingRequestState
    @State private var confirming = false

    init(english: Bool, session: any AIClient, target: String, model: PracticeModel,
         takeID: UUID, state: RecordingRequestState) {
        self.takeID = takeID
        self.state = state
        self.english = english
        self.session = session
        self.target = target
        self.model = model
    }

    private func label(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let config = state.config, config.ready,
               config.primary == .gemini || config.primary == .groq,
               let client = session as? any CloudReviewClient, model.recordingSource is any ReviewTakeSource {
                Label(label("Nhận xét AI trực tuyến", "Online AI review"), systemImage: "waveform.badge.magnifyingglass")
                    .font(.headline)
                Text(takeLabel).font(.subheadline)
                    .accessibilityIdentifier("recording.take")
                Text(disclosure(config)).font(.footnote).foregroundStyle(.secondary)
                    .accessibilityIdentifier("recording.disclosure")
                Text(label("Tối đa 120 giây cho cả lượt, gồm chép lời, chờ và thử lại.",
                           "One 120-second limit for transcription, feedback, waits and retries."))
                    .font(.footnote).foregroundStyle(.secondary)
                if state.busy {
                    ProgressView(status(state.stage))
                    Button(label("Dừng gửi và thử lại", "Stop request and retries"), role: .cancel) { state.stop() }
                        .buttonStyle(SpeaklySecondaryButtonStyle())
                        .accessibilityIdentifier("recording.cancel")
                } else {
                    Button(label("Xem lại trước khi gửi", "Review before sending")) { confirming = true }
                        .buttonStyle(SpeaklySecondaryButtonStyle())
                        .accessibilityIdentifier("recording.review")
                        .alert(label("Gửi bản ghi này?", "Send this recording?"), isPresented: $confirming) {
                            Button(label("Gửi bản ghi", "Send recording")) {
                                guard phase == .active, model.mode == .idle, model.onlineReviewEligible, model.shareableTakeID == takeID,
                                      let grant = CloudApproval(state: config, confirmed: true)
                                else { return }
                                state.start(client: client, target: target, english: english,
                                            grant: grant, model: model, takeID: takeID)
                            }
                            .accessibilityIdentifier("recording.confirm")
                            Button(label("Giữ trên máy", "Keep on device"), role: .cancel) {}
                        } message: {
                            Text(takeLabel + "\n" + disclosure(config) + "\n\n" + target)
                        }
                }
                if let result = state.result { feedback(result) }
            }
            if let error = state.failure {
                Text(error.kind == .audio
                     ? label("Bản thu quá ngắn, quá nhỏ hoặc không hợp lệ. Thử thu lại.", "Too short, quiet or invalid. Try recording again.")
                     : error.message(english: english))
                Text(label("Bạn vẫn có thể nghe lại trên máy.", "You can still replay the take locally."))
                    .font(.footnote)
            }
        }
        .task(id: settingsEpoch) {
            let snapshot = await session.snapshot()
            guard !Task.isCancelled, model.onlineReviewEligible, model.shareableTakeID == takeID else { return }
            if state.config?.revision != snapshot.revision { confirming = false }
            state.refresh(snapshot)
        }
        .onChange(of: phase) { _, next in
            if next != .active { confirming = false; state.stop() }
        }
        .onChange(of: target) { _, _ in confirming = false; state.stop(clearResult: true) }
        .onDisappear { confirming = false; state.stop() }
    }

    private var takeLabel: String {
        let count = String(model.recordedCount)
        let time = model.seconds == 0 ? "<1" : "≈" + String(model.seconds)
        return label("Bản thu số " + count + " · " + time + " giây", "Take " + count + " · " + time + " s")
    }

    private func disclosure(_ config: AIState) -> String {
        let host = config.destination
        let model = config.model(for: config.primary)
        if config.primary == .groq {
            return label("Gửi giọng nói tới \(host) để chép lời bằng Whisper, rồi gửi câu mẫu và bản chép cho \(model). Chỉ nhận xét văn bản, không chấm phát âm. Có thể tốn hạn mức.",
                         "Send audio to \(host) for Whisper, then the sentence and transcript to \(model). Text feedback only, no pronunciation grading. Uses your quota.")
        }
        let own = label("Gửi giọng nói tới \(host) để chép lời, sau đó gửi bản ghi cùng câu mẫu và bản chép cho \(model) để nhận xét. Có thể tốn hạn mức.",
                        "Send audio to \(host) for transcription, then send the recording, sentence and transcript to \(model) for coaching. Uses your quota.")
        let caution = label("Không gửi giọng nhận diện được hoặc dữ liệu cá nhân qua gói Gemini miễn phí.",
                            "Do not send identifiable voice or personal data to unpaid Gemini services.")
        let summary = own + "\n" + caution
        if config.canOfferBackup && config.recordingFallback {
            return summary + "\n" + label("Đã bật dự phòng: nếu lỗi, api.groq.com có thể nhận bản ghi và câu mẫu. Khi đã có bản chép, chỉ gửi văn bản. Tối đa 4 lượt: Gemini → Groq → chờ ít nhất 5 giây → Groq → Gemini.",
                                      "Fallback on: api.groq.com may receive your voice and sentence on failure. Once transcribed, retries send text only. Up to 4 turns: Gemini → Groq → wait at least 5 s → Groq → Gemini.")
        }
        return summary + " " + label("Không gửi sang Groq.", "No Groq handoff.")
    }

    private func status(_ stage: CloudStage) -> String {
        switch stage {
        case .preparing: return label("Đang kiểm tra bản thu…", "Checking recording…")
        case .transcribing(let vendor, let turn):
            return label("Lượt \(turn): \(vendor.title) đang chép lời…", "Turn \(turn): \(vendor.title) is transcribing…")
        case .feedback(let vendor, let turn, let textOnly):
            let mode = textOnly ? label("bản chép", "text") : label("bản ghi", "audio")
            return label("Lượt \(turn): \(vendor.title) đang nhận xét \(mode)…", "Turn \(turn): \(vendor.title) is reviewing \(mode)…")
        case .waiting: return label("Đang chờ lượt dự phòng…", "Waiting for the next attempt…")
        }
    }

    @ViewBuilder private func feedback(_ value: CloudFeedback) -> some View {
        Divider()
        Text(value.provider.title + " · " + (value.textOnly ? label("Chỉ dựa trên văn bản", "Text only")
                                                             : label("Có nghe bản thu", "Audio included")))
            .font(.subheadline.bold())
            .accessibilityIdentifier("recording.feedback.mode")
        Text(label("Bản chép có thể sai. Đây là gợi ý, không phải điểm phát âm.",
                   "Transcripts can be wrong. This is coaching, not a pronunciation score."))
            .font(.footnote)
        row(label("Bản chép", "Transcript"), value.transcript, id: "recording.feedback.transcript")
        row(label("Nội dung", "Meaning"), value.meaning, id: "recording.feedback.meaning")
        row(label("Cách dùng", "Usage"), value.usage)
        if !value.textOnly {
            row(label("Từ cần chú ý", "Focus word"), value.focus)
            row(label("Phát âm", "Pronunciation"), value.pronunciation)
        }
        row(label("Thử nói lại", "Try saying"), value.suggestion)
    }

    @ViewBuilder private func row(_ heading: String, _ body: String, id: String? = nil) -> some View {
        if !body.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(heading).font(.subheadline.bold())
                Text(verbatim: body).textSelection(.enabled)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(id ?? heading)
        }
    }
}

#endif
