#if os(iOS)
import Observation
import SpeaklyCore
import SwiftUI

/// Mount only under an idle recorder and key the view by sentence *and* take.
/// Reading a take is deferred until the final positive user action.
public struct AIRecordingReviewView: View {
    private let english: Bool
    private let session: any AIClient
    private let target: String
    private let recorder: any PracticeAudio
    @Environment(\.scenePhase) private var phase
    @State private var state = RecordingRequestState()
    @State private var confirming = false

    public init(english: Bool, session: any AIClient, target: String, recorder: any PracticeAudio) {
        self.english = english
        self.session = session
        self.target = target
        self.recorder = recorder
    }

    private func label(_ vi: String, _ en: String) -> String { english ? en : vi }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let config = state.config, config.ready,
               config.primary == .gemini || config.primary == .groq,
               let client = session as? any CloudReviewClient, let source = recorder as? any ReviewTakeSource {
                Label(label("Nhận xét AI trực tuyến", "Online AI review"), systemImage: "waveform.badge.magnifyingglass")
                    .font(.headline)
                Text(disclosure(config)).font(.footnote).foregroundStyle(.secondary)
                if state.busy {
                    ProgressView(status(state.stage))
                    Button(label("Dừng gửi và thử lại", "Stop request and retries"), role: .cancel) { state.stop() }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("recording.cancel")
                } else {
                    Button(label("Xem lại trước khi gửi", "Review before sending")) { confirming = true }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("recording.review")
                        .alert(label("Gửi bản ghi này?", "Send this recording?"), isPresented: $confirming) {
                            Button(label("Gửi bản ghi", "Send recording")) {
                                guard phase == .active, let grant = CloudApproval(state: config, confirmed: true)
                                else { return }
                                state.start(client: client, source: source, target: target, english: english, grant: grant)
                            }
                            .accessibilityIdentifier("recording.confirm")
                            Button(label("Giữ trên máy", "Keep on device"), role: .cancel) {}
                        } message: {
                            Text(disclosure(config) + "\n\n" + target)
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
        .task(id: target) {
            let snapshot = await session.snapshot()
            guard !Task.isCancelled else { return }
            state.config = snapshot
        }
        .onChange(of: phase) { _, next in
            if next != .active { confirming = false; state.stop() }
        }
        .onChange(of: target) { _, _ in confirming = false; state.stop() }
        .onDisappear { confirming = false; state.stop() }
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
        if config.canOfferBackup && config.recordingFallback {
            return own + "\n" + label("Đã bật dự phòng: nếu lỗi, api.groq.com có thể nhận bản ghi và câu mẫu. Khi đã có bản chép, chỉ gửi văn bản. Tối đa 4 lượt: Gemini → Groq → chờ ít nhất 5 giây → Groq → Gemini.",
                                      "Fallback on: api.groq.com may receive your voice and sentence on failure. Once transcribed, retries send text only. Up to 4 turns: Gemini → Groq → wait at least 5 s → Groq → Gemini.")
        }
        return own + " " + label("Không gửi sang Groq.", "No Groq handoff.")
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
        Text(label("Bản chép có thể sai. Đây là gợi ý, không phải điểm phát âm.",
                   "Transcripts can be wrong. This is coaching, not a pronunciation score."))
            .font(.footnote)
        row(label("Bản chép", "Transcript"), value.transcript)
        row(label("Nội dung", "Meaning"), value.meaning)
        row(label("Cách dùng", "Usage"), value.usage)
        if !value.textOnly {
            row(label("Từ cần chú ý", "Focus word"), value.focus)
            row(label("Phát âm", "Pronunciation"), value.pronunciation)
        }
        row(label("Thử nói lại", "Try saying"), value.suggestion)
    }

    @ViewBuilder private func row(_ heading: String, _ body: String) -> some View {
        if !body.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(heading).font(.subheadline.bold())
                Text(verbatim: body).textSelection(.enabled)
            }.accessibilityElement(children: .combine)
        }
    }
}

@MainActor @Observable
private final class RecordingRequestState {
    var config: AIState?
    var result: CloudFeedback?
    var failure: AIFailure?
    var stage: CloudStage = .preparing
    var busy = false
    private var token = UUID()
    private var operation: Task<Void, Never>?

    func stop() {
        token = UUID()
        operation?.cancel()
        operation = nil
        busy = false
        result = nil
        failure = nil
        stage = .preparing
    }

    func start(client: any CloudReviewClient, source: any ReviewTakeSource, target: String,
               english: Bool, grant: CloudApproval) {
        guard !busy else { return }
        stop()
        let id = token
        busy = true
        operation = Task { @MainActor in
            defer { if id == token { busy = false; operation = nil } }
            do {
                let current = await client.snapshot()
                guard token == id, !Task.isCancelled else { return }
                config = current
                guard grant.valid(in: current) else { throw AIFailure(.cancelled) }
                let data = try source.takeForApprovedReview()
                let response = try await client.reviewRecording(audio: data, target: target, english: english,
                                                                 approval: grant) { [weak self] stage in
                    Task { @MainActor [weak self] in
                        guard let self, self.token == id, self.busy else { return }
                        self.stage = stage
                    }
                }
                guard id == token, !Task.isCancelled else { return }
                result = response
            } catch {
                let snapshot = await client.snapshot()
                guard id == token, !Task.isCancelled else { return }
                config = snapshot
                failure = (error as? AIFailure) ?? AIFailure(.cancelled)
            }
        }
    }
}
#endif
