#if os(iOS)
import SpeaklyCore
import SwiftUI

public struct PracticeScreen: View {
    @Environment(ReviewModel.self) private var reviewStore: ReviewModel?
    private let model: PracticeModel
    private let english: Bool
    private let session: (any AIClient)?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: PracticeModel, english: Bool, session: (any AIClient)? = nil) {
        self.session = session
        self.model = model
        self.english = english
    }

    private func text(_ vi: String, _ en: String) -> String { english ? en : vi }

    public var body: some View {
        Group {
            if let session = model.practice {
                lesson(session)
            } else if model.problem == .content {
                ContentUnavailableView(
                    text("Thiếu bài mẫu", "Missing lesson"),
                    systemImage: "book.closed",
                    description: Text(text("Kiểm tra lại bản cài. Mã: LESSON_INVALID",
                                           "Check your installation. Code: LESSON_INVALID"))
                )
            } else {
                ProgressView(text("Đang mở bài…", "Opening lesson…"))
            }
        }
        .task { await model.load() }
        .onChange(of: scenePhase) { _, state in
            // Permission UI can briefly make us inactive. Backgrounding always cancels it.
            if state == .background || (state == .inactive && model.mode != .requesting && model.mode != .idle) {
                model.interrupt()
            }
        }
        .onDisappear { model.interrupt() }
    }

    private func lesson(_ session: Practice) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if model.storageWarning {
                    Label(text("Chưa lưu được vị trí. Đừng đóng ứng dụng lúc này. (POSITION_UNAVAILABLE)",
                               "Could not save your place. Please keep the app open. (POSITION_UNAVAILABLE)"),
                          systemImage: "exclamationmark.triangle")
                        .font(.callout)
                }
                if session.step == .complete {
                    completion(session)
                } else {
                    heading(session)
                    promptCard(session.current)
                    controlPanel
                    if let issue = model.problem {
                        errorNote(issue)
                    } else if model.stoppedAtLimit && model.hasTake {
                        Text(text("Đã dừng ở giới hạn 45 giây.", "Stopped at the 45-second limit."))
                            .font(.callout)
                    }
                    if session.step == .compare {
                        Label(text("Thử nghe xen kẽ hai bản. Điểm nhấn và âm cuối đã giống chưa?",
                                   "Alternate both clips. Do the stress and final sounds match?"),
                              systemImage: "ear")
                            .font(.callout)
                    }
                    OfflineFeedback(reference: session.current.english, model: model, english: english,
                                    session: self.session)
                        .id(session.current.id + ":" + String(model.recordedCount))
                    navigation(session)
                }
            }
            .padding(20)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: session.index)
        .id(session.current.id)
    }

    private func heading(_ session: Practice) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("\(session.lesson.level)  ·  " + text("Học ngoại tuyến", "Offline practice"),
                  systemImage: "checkmark.circle")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Text(english ? session.lesson.titleEN : session.lesson.titleVI)
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
            let index = session.index + 1
            let total = session.lesson.lines.count
            Text(text("Câu \(index)/\(total)", "Sentence \(index) of \(total)"))
                .font(.subheadline)
                .accessibilityIdentifier("lesson.counter")
            ProgressView(value: Double(index), total: Double(total))
                .accessibilityHidden(true)
        }
    }

    private func promptCard(_ line: Prompt) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(line.english)
                .font(.system(.title2, design: .rounded, weight: .bold))
                .accessibilityIdentifier("lesson.prompt")
                #if DEBUG && targetEnvironment(simulator)
                .accessibilityValue(ProcessInfo.processInfo.arguments.contains("-uiTesting")
                    ? (model.lastPersistedPosition == model.practice?.position ? "committed" : "pending") : "")
                #endif
            Text("/\(line.ipa)/").foregroundStyle(.secondary)
            Text(line.vietnamese).font(.body)
            Divider()
            Label(english ? line.tipEN : line.tipVI, systemImage: "lightbulb")
                .font(.callout)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20))
    }

    private var controlPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            if model.mode == .sample || model.mode == .replay {
                wide(text("Dừng phát", "Stop playback"), "stop.fill", "audio.cancel") { model.interrupt() }
            } else {
                wide(text("Nghe mẫu", "Listen to example"), "speaker.wave.2.fill",
                     "audio.sample") { model.play(own: false, pace: reviewStore?.page?.pace ?? .normal) }
                    .disabled(model.mode != .idle)
            }
            if model.mode == .recording {
                wide(text("Dừng ghi", "Stop recording") + " · \(model.seconds)/45 s",
                     "stop.circle.fill", "audio.finish") { model.stop() }
                    .tint(.red)
            } else if model.mode == .processing || model.mode == .requesting {
                ProgressView(text("Đang chuẩn bị âm thanh…", "Preparing audio…"))
                    .frame(minHeight: 48)
            } else {
                wide(model.hasTake ? text("Ghi lại", "Try again") : text("Ghi âm", "Record"),
                     "mic.fill", "audio.record") { model.record() }
                    .disabled(model.mode != .idle)
            }
            if model.hasTake {
                wide(text("Nghe bản của tôi", "Play my recording"), "play.fill",
                     "audio.replay") { model.play(own: true) }
                    .disabled(model.mode != .idle)
            }
            SamplePacePicker(model: model, english: english)
            Text(text("Tối đa 45 giây. Chỉ gửi bản thu đến AI sau khi bạn xác nhận. Bản thu trên máy mất khi chuyển câu hoặc thoát hẳn.",
                      "Up to 45 seconds. Only sent to AI after you confirm. The local take is discarded on sentence change or quit."))
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func wide(_ title: String, _ icon: String, _ id: String,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 38)
        }
        .buttonStyle(.borderedProminent)
        .accessibilityIdentifier(id)
    }

    private func errorNote(_ issue: PracticeError) -> some View {
        let message: String
        switch issue {
        case .microphoneDenied:
            message = text("Bạn vẫn có thể nghe và đọc. Để ghi âm, bật micrô trong Cài đặt → Speakly.",
                           "You can still listen and read. Enable Microphone in Settings → Speakly to record.")
        case .interrupted:
            message = text("Âm thanh đã dừng. Bấm lại khi bạn sẵn sàng.",
                           "Audio stopped. Try again when ready.")
        case .silent:
            message = text("Chưa nghe rõ giọng nói. Thử nói gần micrô hơn.",
                           "Your voice was too quiet. Try moving closer to the microphone.")
        default:
            message = text("Chưa phát hoặc ghi được. Kiểm tra loa và micrô rồi thử lại.",
                           "Check your speaker and microphone, then try again.")
        }
        return Text("\(message) (\(issue.rawValue))")
            .font(.callout).accessibilityIdentifier("audio.issue")
    }

    private func navigation(_ session: Practice) -> some View {
        let end = session.index + 1 == session.lesson.lines.count
        return HStack(spacing: 14) {
            if session.index > 0 {
                Button(text("Câu trước", "Previous")) { model.navigate(back: true) }
                    .accessibilityIdentifier("lesson.previous")
            }
            Spacer()
            Button(end ? text("Kết thúc", "Finish") : text("Câu tiếp", "Next sentence")) {
                model.navigate(back: false)
            }.accessibilityIdentifier("lesson.next")
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .disabled(model.mode != .idle)
    }

    private func completion(_ session: Practice) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            Image(systemName: "checkmark.seal.fill").font(.largeTitle).foregroundStyle(.green)
            Text(text("Đã đến cuối bài", "End of lesson")).font(.title.bold())
            Text(english ? session.lesson.titleEN : session.lesson.titleVI)
            wide(text("Luyện lại từ đầu", "Practice again"), "repeat",
                 "lesson.restart") { model.navigate(back: false) }
        }
    }
}
#endif
