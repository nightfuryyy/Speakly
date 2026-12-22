#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// Asks Gemini, with the learner's own key, for captions of one 2-minute excerpt of the open
/// video. Sends only the video address and the start time, and only after the button is tapped.
/// The reply is WebVTT for the caller's regular caption importer.
public struct YouTubeAICaptionsPanel: View {
    public typealias Client = any AIClient & YouTubeCaptionClient

    private let clip: YouTubeClip
    private let english: Bool
    private let client: Client
    private let receive: (String) -> Void
    @State private var start: Int
    @State private var request: UUID?
    @State private var issue: String?

    public init(clip: YouTubeClip, english: Bool, client: Client, receive: @escaping (String) -> Void) {
        self.clip = clip
        self.english = english
        self.client = client
        self.receive = receive
        _start = State(initialValue: Self.clamp(clip.start))
    }

    private static let latest = Int(YouTubeCaptions.ceiling) - YouTubeAICaptions.window
    private static func clamp(_ value: Int) -> Int { min(max(0, value), latest) }
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    private var startLabel: String {
        let minutes = start / 60, seconds = start % 60
        let range = String(format: "%d:%02d–%d:%02d", minutes, seconds,
                           (start + YouTubeAICaptions.window) / 60, (start + YouTubeAICaptions.window) % 60)
        return t("Đoạn ", "Excerpt ") + range
    }

    public var body: some View {
        SpeaklyMoreOptions(t("Tạo phụ đề bằng Gemini", "Make captions with Gemini"),
                           identifier: "youtube.captions.ai") {
            HStack(alignment: .firstTextBaseline) {
                Text(t("Mỗi lần 2 phút, video phải công khai.", "Two minutes at a time; the video must be public."))
                    .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                SpeaklyInfoButton(t("Gửi gì đi?", "What is sent?"),
                                  message: t("Chỉ gửi đường link video và mốc thời gian tới Gemini bằng khóa của bạn. Không gửi phụ đề, bài làm hay âm thanh. Gói Gemini miễn phí có thể dùng nội dung gửi đi để cải tiến dịch vụ.",
                                             "Only the video link and the time range go to Gemini with your key. No captions, answers or audio. Gemini's free tier may use what you send to improve its service."),
                                  identifier: "youtube.captions.ai.info")
            }
            Stepper(value: $start, in: 0...Self.latest, step: 30) {
                Text(startLabel).monospacedDigit()
            }
            .disabled(request != nil)
            .accessibilityIdentifier("youtube.captions.ai.start")
            if request == nil {
                Button(t("Tạo phụ đề cho đoạn này", "Make captions for this excerpt")) {
                    issue = nil
                    request = UUID()
                }
                .buttonStyle(SpeaklyStepButtonStyle(primary: true))
                .accessibilityIdentifier("youtube.captions.ai.make")
            } else {
                HStack {
                    ProgressView()
                    Text(t("Gemini đang xem video…", "Gemini is watching the video…")).font(.callout)
                    Spacer()
                    Button(t("Hủy", "Cancel"), role: .cancel) { request = nil }
                        .buttonStyle(SpeaklyLinkButtonStyle())
                        .accessibilityIdentifier("youtube.captions.ai.cancel")
                }
            }
            if let issue {
                Label(issue, systemImage: "exclamationmark.triangle").font(.callout)
                    .accessibilityIdentifier("youtube.captions.ai.issue")
            }
        }
        .task(id: request) {
            guard let id = request else { return }
            let excerpt = start
            do {
                let revision = await client.snapshot().revision
                let vtt = try await client.youtubeCaptions(for: clip, start: excerpt, revision: revision)
                try Task.checkCancellation()
                guard request == id else { return }
                receive(vtt)
            } catch {
                guard request == id, !Task.isCancelled else { return }
                issue = message(error)
            }
            if request == id { request = nil }
        }
        // The task above restarts when the tab returns; never send again without a new tap.
        .onDisappear { request = nil }
    }

    private func message(_ error: any Error) -> String {
        if (error as? YouTubeAICaptions.Failure) == .noSpeech {
            return t("Không nghe thấy lời tiếng Anh trong đoạn này. Hãy đổi mốc bắt đầu.",
                     "No English speech in this excerpt. Try another start time.")
        }
        if let failure = error as? AIFailure {
            if failure.kind == .schema {
                return t("Gemini chưa đọc được video. Kiểm tra video công khai hoặc dán phụ đề.",
                         "Gemini could not read the video. Check that it is public, or paste captions.")
            }
            return failure.message(english: english)
        }
        return t("Chưa tạo được phụ đề. Thử lại hoặc dán phụ đề.", "Could not make captions. Retry or paste captions.")
    }
}
#endif
