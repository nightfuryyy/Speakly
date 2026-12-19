#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

public struct PracticeScreen: View {
    @Environment(ReviewModel.self) private var reviewStore: ReviewModel?
    private let model: PracticeModel
    private let english: Bool
    private let session: (any AIClient)?
    private let isBookmarked: Bool
    private let canBookmark: Bool
    private let onToggleBookmark: (@MainActor () -> Void)?
    private let onShortcut: (@MainActor (PracticeShortcut) -> Void)?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.colorScheme) private var scheme

    public init(model: PracticeModel, english: Bool, session: (any AIClient)? = nil,
                isBookmarked: Bool = false, canBookmark: Bool = false,
                onToggleBookmark: (@MainActor () -> Void)? = nil,
                onShortcut: (@MainActor (PracticeShortcut) -> Void)? = nil) {
        self.session = session
        self.model = model
        self.english = english
        self.isBookmarked = isBookmarked
        self.canBookmark = canBookmark
        self.onToggleBookmark = onToggleBookmark
        self.onShortcut = onShortcut
    }

    private func text(_ vi: String, _ en: String) -> String { english ? en : vi }

    public var body: some View {
        Group {
            if let session = model.practice {
                lesson(session)
                    .id(session.lesson.id)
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
        .speaklyPage()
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
            VStack(alignment: .leading, spacing: 12) {
                PracticePageHeader(english: english, onShortcut: onShortcut)
                    .disabled(model.mode != .idle)
                if model.storageWarning {
                    Label(text("Chưa lưu được vị trí. Đừng đóng ứng dụng lúc này. (POSITION_UNAVAILABLE)",
                               "Could not save your place. Please keep the app open. (POSITION_UNAVAILABLE)"),
                          systemImage: "exclamationmark.triangle")
                        .font(.callout).foregroundStyle(SpeaklyWeb.danger)
                }
                if session.step == .complete {
                    completion(session)
                } else {
                    VStack(spacing: 0) {
                        PracticeLessonBanner(practice: session, english: english)
                        Rectangle().fill(SpeaklyWeb.line).frame(height: 1).accessibilityHidden(true)
                        VStack(spacing: 14) {
                            PracticeStepStrip(step: session.step, english: english)
                            prompt(session.current)
                            sampleControls(session.step)
                            recorder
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
                            Text(text("Tối đa 45 giây. Chỉ gửi bản thu đến AI sau khi bạn xác nhận. Bản thu trên máy mất khi chuyển câu hoặc thoát hẳn.",
                                      "Up to 45 seconds. Only sent to AI after you confirm. The local take is discarded on sentence change or quit."))
                                .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                                .frame(maxWidth: 480)
                            OfflineFeedback(reference: session.current.english, model: model, english: english,
                                            session: self.session)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(session.current.id + ":" + String(model.recordedCount))
                            navigation(session)
                        }
                        .padding(16)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: SpeaklyWeb.cardRadius, style: .continuous))
                    .speaklyPanel()

                    VStack(alignment: .leading, spacing: 7) {
                        Label(text("Mẹo phát âm", "Pronunciation tip"), systemImage: "lightbulb")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(SpeaklyWeb.accentDark)
                        Text(english ? session.current.tipEN : session.current.tipVI).font(.callout)
                        Label(session.lesson.id == "topic:topic-0"
                              ? text("Bài mẫu có sẵn trên máy", "Example audio is built in")
                              : text("Nghe mẫu bằng giọng Anh Mỹ có sẵn trên thiết bị",
                                     "Sample audio uses the US English voice installed on this device"),
                              systemImage: "checkmark.circle")
                            .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .speaklyPanel()
                }
            }
            .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 24)
            .frame(maxWidth: 704, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: session.index)
    }

    private func prompt(_ line: Prompt) -> some View {
        VStack(spacing: 8) {
            Text(verbatim: line.english)
                .font(.system(line.english.count > 40 ? .title3 : .title, design: .serif, weight: .regular))
                .foregroundStyle(SpeaklyWeb.ink)
                .accessibilityIdentifier("lesson.prompt")
                #if DEBUG && targetEnvironment(simulator)
                .accessibilityValue(ProcessInfo.processInfo.arguments.contains("-uiTesting")
                    ? (model.lastPersistedPosition == model.practice?.position ? "committed" : "pending") : "")
                #endif
            Text(verbatim: "/\(line.ipa)/")
                .font(.system(.subheadline, design: .monospaced))
                .foregroundStyle(SpeaklyWeb.accentDark)
            let layout = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 4))
            layout {
                Text(verbatim: line.vietnamese).font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
                if let onToggleBookmark {
                    Button(action: onToggleBookmark) {
                        Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                            .foregroundStyle(isBookmarked ? SpeaklyWeb.accentDark : SpeaklyWeb.muted)
                            .font(.subheadline)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!canBookmark || model.mode != .idle)
                    .accessibilityLabel(isBookmarked ? text("Bỏ lưu", "Remove bookmark") : text("Lưu câu", "Bookmark"))
                    .accessibilityIdentifier("sentence.save")
                }
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func sampleControls(_ step: Step) -> some View {
        let playing = model.mode == .sample || model.mode == .replay
        let primary = step == .listen || playing
        let layout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button {
                if playing { model.interrupt() }
                else { model.play(own: false, pace: reviewStore?.page?.pace ?? .normal) }
            } label: {
                Label(playing ? text("Dừng phát", "Stop playback") : text("Nghe mẫu", "Listen to example"),
                      systemImage: playing ? "stop.fill" : "speaker.wave.2")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 44)
                    .foregroundStyle(primary ? SpeaklyWeb.nightInk : SpeaklyWeb.accentDark)
                    .background(primary ? SpeaklyWeb.brandFill : SpeaklyWeb.accentSoft,
                                in: RoundedRectangle(cornerRadius: 4))
            }
            .buttonStyle(.plain)
            .disabled(!playing && model.mode != .idle)
            .accessibilityIdentifier(playing ? "audio.cancel" : "audio.sample")
            SamplePacePicker(model: model, english: english, compact: true)
        }
    }

    private var recorder: some View {
        VStack(spacing: 6) {
            if model.mode == .processing || model.mode == .requesting {
                ProgressView(text("Đang chuẩn bị âm thanh…", "Preparing audio…"))
                    .frame(minHeight: 74)
            } else {
                let live = model.mode == .recording
                let recordLabel = live ? text("Dừng ghi", "Stop recording")
                    : model.hasTake ? text("Ghi lại", "Try again") : text("Ghi âm", "Record")
                let useAccent = live || model.practice?.step != .listen
                let foreground = live && scheme == .dark ? SpeaklyWeb.night
                    : useAccent ? SpeaklyWeb.nightInk : SpeaklyWeb.accentDark
                HStack(spacing: 16) {
                    if !type.isAccessibilitySize { PracticeWave(recording: live, reversed: false) }
                    Button {
                        if live { model.stop() } else { model.record() }
                    } label: {
                        Image(systemName: live ? "stop.fill" : "mic")
                            .font(.title2.weight(.medium))
                            .frame(width: 66, height: 66)
                            .foregroundStyle(foreground)
                            .background(live ? SpeaklyWeb.danger : useAccent ? SpeaklyWeb.brandFill : SpeaklyWeb.surface,
                                        in: Circle())
                            .padding(6)
                            .background(SpeaklyWeb.accentSoft, in: Circle())
                            .overlay { Circle().strokeBorder(SpeaklyWeb.accent.opacity(0.3)) }
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!live && model.mode != .idle)
                    .accessibilityLabel(recordLabel)
                    .accessibilityValue(live ? text("\(model.seconds) giây", "\(model.seconds) seconds") : "")
                    .accessibilityIdentifier(live ? "audio.finish" : "audio.record")
                    if !type.isAccessibilitySize { PracticeWave(recording: live, reversed: true) }
                }
                Text(recordLabel + (live ? " · \(model.seconds)/45 s" : ""))
                    .font(.system(.footnote, design: .monospaced, weight: .medium))
                    .foregroundStyle(live ? SpeaklyWeb.danger : SpeaklyWeb.muted)
                    .accessibilityHidden(true)
            }
            if model.hasTake {
                Button { model.play(own: true) } label: {
                    Label(text("Nghe bản của tôi", "Play my recording"), systemImage: "play.fill")
                }
                .buttonStyle(SpeaklySecondaryButtonStyle())
                .disabled(model.mode != .idle).accessibilityIdentifier("audio.replay")
            }
        }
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
            .font(.callout).foregroundStyle(SpeaklyWeb.danger)
            .accessibilityIdentifier("audio.issue")
    }

    private func navigation(_ session: Practice) -> some View {
        let end = session.index + 1 == session.lesson.lines.count
        let layout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 8))
        return VStack(spacing: 10) {
            Divider()
            layout {
                Button { model.navigate(back: true) } label: {
                    Label(text("Câu trước", "Previous"), systemImage: "arrow.left")
                }
                .buttonStyle(SpeaklySecondaryButtonStyle())
                .disabled(session.index == 0)
                .accessibilityIdentifier("lesson.previous")
                if !type.isAccessibilitySize { Spacer(minLength: 2) }
                Button { model.navigate(back: false) } label: {
                    HStack(spacing: 5) {
                        Text(end ? text("Kết thúc", "Finish") : text("Câu tiếp", "Next sentence"))
                        Image(systemName: "arrow.right").accessibilityHidden(true)
                    }
                }
                .buttonStyle(SpeaklyPrimaryButtonStyle())
                .accessibilityIdentifier("lesson.next")
            }
        }
        .disabled(model.mode != .idle)
    }

    private func completion(_ session: Practice) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "checkmark.seal.fill").font(.largeTitle).foregroundStyle(SpeaklyWeb.emerald)
                .accessibilityHidden(true)
            SpeaklyDisplay(text("Đã đến cuối bài", "End of lesson"), style: .title)
                .accessibilityAddTraits(.isHeader)
            Text(english ? session.lesson.titleEN : session.lesson.titleVI)
            Button { model.navigate(back: false) } label: {
                Label(text("Luyện lại từ đầu", "Practice again"), systemImage: "repeat")
            }
            .buttonStyle(SpeaklyPrimaryButtonStyle())
            .accessibilityIdentifier("lesson.restart")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .speaklyPanel()
    }
}
#endif
