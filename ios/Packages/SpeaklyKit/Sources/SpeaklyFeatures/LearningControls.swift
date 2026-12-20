#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

struct LearningControls: View {
    @Environment(ReviewModel.self) private var reviewStore: ReviewModel?
    let model: PracticeModel
    let english: Bool
    let canRecord: Bool
    let deviceVoice: Bool
    var canReviewOnline = false
    var feedbackPrompt: LocalFeedbackPrompt? = nil
    var feedbackSession: (any AIClient)? = nil

    private func text(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.mode == .sample || model.mode == .replay {
                control(text("Dừng phát", "Stop playback"), "stop.fill", "cancel") {
                    model.interrupt()
                }
            } else {
                control(deviceVoice ? text("Nghe giọng máy", "Listen to device voice")
                                    : text("Nghe mẫu", "Listen to sample"),
                        "speaker.wave.2.fill", "play") { model.play(own: false, pace: reviewStore?.page?.pace ?? .normal) }
                    .disabled(model.mode != .idle)
            }
            if canRecord {
                recordingControls
                if feedbackPrompt != nil && model.maxRecordingSeconds > 45 && !model.localFeedback.expanded {
                    Text(text("Bản thu trên 45 giây được chép thành hai đoạn trên máy. Nếu không chép được, bạn vẫn có thể nghe lại.",
                              "Takes longer than 45 seconds are transcribed in two parts on device. You can still replay if transcription fails."))
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Text(canReviewOnline
                     ? text("Tối đa \(model.maxRecordingSeconds) giây. Chỉ gửi khi bạn xác nhận. Bản thu trên máy mất khi rời câu.",
                            "Up to \(model.maxRecordingSeconds) seconds. Send only after confirming. Leaving this sentence clears the local take.")
                     : text("Tối đa \(model.maxRecordingSeconds) giây. Bản thu chỉ ở trên thiết bị và được bỏ khi rời câu này.",
                            "Up to \(model.maxRecordingSeconds) seconds. Your recording stays on this device until you leave this step."))
                    .font(.footnote).foregroundStyle(.secondary)
            }
            SamplePacePicker(model: model, english: english)
            if let issue = model.problem {
                Label(message(issue), systemImage: "info.circle").font(.callout)
                    .accessibilityIdentifier("library.audio.error")
            } else if model.hasTake && model.stoppedAtLimit {
                Text(text("Đã dừng ở \(model.maxRecordingSeconds) giây.", "Stopped at the \(model.maxRecordingSeconds)-second limit.")).font(.callout)
            }
        }
    }

    @ViewBuilder private var recordingControls: some View {
        switch model.mode {
        case .recording:
            control(text("Dừng ghi", "Stop recording") + " · \(model.seconds)/\(model.maxRecordingSeconds) s", "stop.circle", "stop") {
                model.stop()
            }
        case .requesting, .processing:
            ProgressView(text("Đang chuẩn bị âm thanh…", "Preparing audio…")).frame(minHeight: 48)
        default:
            control(model.hasTake ? text("Ghi lại", "Try again") : text("Ghi âm", "Record"),
                    "mic.fill", "record") { model.record() }.disabled(model.mode != .idle)
        }
        if model.hasTake {
            control(text("Nghe lại bản thu", "Play my recording"), "play.fill", "replay") {
                model.play(own: true)
            }
            .disabled(model.mode != .idle)
        }
        if let feedbackPrompt {
            OfflineFeedback(prompt: feedbackPrompt, model: model, english: english, session: feedbackSession)
                .id(model.practice?.current.id)
        }
    }

    private func control(_ name: String, _ icon: String, _ id: String,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(name, systemImage: icon).frame(maxWidth: .infinity, minHeight: 36)
        }
        .buttonStyle(SpeaklyAudioButtonStyle((id == "stop" || id == "cancel") ? .stop : id == "record" ? .primary : .idle))
        .accessibilityIdentifier("library.audio." + id)
    }

    private func message(_ issue: PracticeError) -> String {
        switch issue {
        case .microphoneDenied:
            return text("Để ghi âm, bật micrô trong Cài đặt → Speakly.",
                        "Enable Microphone in Settings → Speakly to record.")
        case .interrupted:
            return text("Âm thanh đã dừng. Bạn có thể thử lại.", "Audio stopped. You can try again.")
        case .silent:
            return text("Chưa nghe rõ. Thử ghi lại ở nơi yên tĩnh.", "Not enough sound. Record again in a quiet place.")
        case .unavailable:
            return text("Kiểm tra thiết bị âm thanh và giọng đọc tiếng Anh (Mỹ) đã tải trên máy.",
                        "Check your audio device and downloaded English (US) voice.")
        case .content, .storage:
            return text("Không đọc được bài này. Kiểm tra lại bản cài.", "Could not read this lesson. Check your installation.")
        }
    }
}
#endif
