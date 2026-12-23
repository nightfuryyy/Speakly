#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI
import UIKit
import UniformTypeIdentifiers

public struct PracticeScreen: View {
    @Environment(ReviewModel.self) private var reviewStore: ReviewModel?
    private let model: PracticeModel
    private let english: Bool
    private let session: (any AIClient)?
    private let isBookmarked: Bool
    private let canBookmark: Bool
    private let onToggleBookmark: (@MainActor () -> Void)?
    private let onShortcut: (@MainActor (PracticeShortcut) -> Void)?
    private let sampleGuideToken: Int
    private let onlyCompactVoice: (@Sendable () async -> Bool)?
    @State private var newCard: ReviewCard?
    @State private var pickingTake = false
    @Environment(\.openURL) private var openURL
    /// Set after the first successful recording. Hides newcomer hints from then on.
    @AppStorage(PracticeOnboarding.key) private var practiced = false
    @AppStorage("speakly.today.stepsCollapsed") private var stepsCollapsed = true
    @State private var sampleVoices: [AIVoice] = []
    @State private var sampleHighlighted = false
    @State private var lessonViewport = CGSize(width: 375, height: 550)
    @AccessibilityFocusState(for: .voiceOver) private var sampleFocused: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.colorScheme) private var scheme
    @ScaledMetric(relativeTo: .title2) private var preferredPromptSize = 24.0

    public init(model: PracticeModel, english: Bool, session: (any AIClient)? = nil,
                isBookmarked: Bool = false, canBookmark: Bool = false,
                onToggleBookmark: (@MainActor () -> Void)? = nil,
                onShortcut: (@MainActor (PracticeShortcut) -> Void)? = nil,
                sampleGuideToken: Int = 0,
                onlyCompactVoice: (@Sendable () async -> Bool)? = nil) {
        self.session = session
        self.model = model
        self.english = english
        self.isBookmarked = isBookmarked
        self.canBookmark = canBookmark
        self.onToggleBookmark = onToggleBookmark
        self.onShortcut = onShortcut
        self.sampleGuideToken = sampleGuideToken
        self.onlyCompactVoice = onlyCompactVoice
    }

    private func text(_ vi: String, _ en: String) -> String { english ? en : vi }

    public var body: some View {
        page
            .keepScreenAwake(model.mode == .recording)
            .sensoryFeedback(trigger: model.mode) { (old: PracticeModel.Mode, new: PracticeModel.Mode) -> SensoryFeedback? in
                Self.recordingFeedback(old, new)
            }
            .onChange(of: model.recordedCount) { _, count in
                if count > 0 && !practiced { practiced = true }
            }
            .fileImporter(isPresented: $pickingTake, allowedContentTypes: [.audio]) { result in
                if case .success(let url) = result { model.importLocalTake(url) }
            }
    }

    /// Kept out of `body` so the type checker solves two short modifier chains.
    private static func recordingFeedback(_ old: PracticeModel.Mode, _ new: PracticeModel.Mode) -> SensoryFeedback? {
        // iOS mutes vibration once the microphone is open, so confirm the tap itself.
        if new == .requesting { return .start }
        return old == .recording ? .stop : nil
    }

    private var page: some View {
        Group {
            if let session = model.practice {
                lesson(session)
                    .id(session.lesson.id)
            } else if model.problem == .content {
                ContentUnavailableView(
                    text("Thiếu bài mẫu", "Missing lesson"),
                    systemImage: "book.closed",
                    description: Text(text("Hãy cài lại ứng dụng.", "Please reinstall the app."))
                )
            } else {
                ProgressView(text("Đang mở bài…", "Opening lesson…"))
            }
        }
        .speaklyPage()
        .sheet(item: $newCard) { card in
            if let reviewStore { ReviewEditor(model: reviewStore, card: card, english: english) }
        }
        .task { await model.load() }
        .sampleVoices(from: session, into: $sampleVoices)
        .onChange(of: scenePhase) { _, state in
            // Control Center, Notification Center and permission prompts only make us inactive.
            if state == .background { model.suspend() }
        }
        .onDisappear { model.suspend() }
    }

    private func lesson(_ session: Practice) -> some View {
        // The website switches at a 720px full viewport. The native viewport has
        // already given the status bar, two masthead rows and dock their safe areas.
        let compact = lessonViewport.height <= 550 && !type.isAccessibilitySize
        let wide = lessonViewport.width > 420
        let width = min(704, lessonViewport.width * 0.932)
        return ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: compact ? 8 : 12) {
                    PracticePageHeader(english: english, widePhone: wide, onShortcut: onShortcut, compact: compact,
                                       newcomer: !PracticeOnboarding.done(practiced))
                        .id("today.start")
                        .disabled(model.mode != .idle)
                    if model.storageWarning {
                        Label(text("Chưa lưu được vị trí bài. Đừng đóng ứng dụng lúc này.",
                                   "Could not save your place. Please keep the app open."),
                              systemImage: "exclamationmark.triangle")
                            .font(.callout).foregroundStyle(SpeaklyWeb.danger)
                    }
                    if session.step == .complete { completion(session) }
                    else { exercise(session, compact: compact) }
                }
                .frame(width: width, alignment: .leading)
                .padding(.top, compact ? 4 : 8).padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: sampleGuideToken) { _, _ in
                sampleHighlighted = true
                if reduceMotion { scroll.scrollTo("today.sample-group", anchor: .center) }
                else { withAnimation(.easeOut(duration: 0.18)) { scroll.scrollTo("today.sample-group", anchor: .center) } }
                sampleFocused = true
            }
            .onChange(of: session.index) { _, _ in
                sampleHighlighted = false
                scroll.scrollTo("today.start", anchor: .top)
            }
            .onChange(of: model.shareableTakeID) { _, take in
                if take != nil { scroll.scrollTo("today.recorder", anchor: .top) }
            }
        }
        .background {
            SpeaklyViewportSensor { size in
                if lessonViewport != size { lessonViewport = size }
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: session.index)
    }

    private func exercise(_ session: Practice, compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 0) {
                PracticeLessonBanner(practice: session, english: english, compact: compact)
                Rectangle().fill(SpeaklyWeb.line).frame(height: 1).accessibilityHidden(true)
                VStack(spacing: 0) {
                    PracticeStepStrip(step: session.step, english: english,
                                      returning: PracticeOnboarding.done(practiced), stored: $stepsCollapsed)
                        .id(session.current.id)
                        .padding(.bottom, compact ? 2 : 7)
                    prompt(session.current, compact: compact)
                    sampleControls(session.step)
                        .padding(.top, compact ? 9 : 13)
                        .id("today.sample-group")
                    if !sampleVoices.isEmpty {
                        SampleVoiceNote(voices: sampleVoices, english: english).padding(.top, 6)
                    } else if let onlyCompactVoice, PracticeOnboarding.done(practiced) {
                        BetterVoiceTip(english: english, onlyCompactVoice: onlyCompactVoice)
                    }
                    recorder(compact: compact)
                        .id("today.recorder")
                        .padding(.top, compact ? 9 : 22)
                    OfflineFeedback(prompt: .reference(session.current.english), model: model, english: english,
                                    session: self.session)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .id(session.current.id)
                        .padding(.top, 6)
                    practiceNotes(session)
                        .padding(.top, 10)
                    navigation(session)
                        .padding(.top, 10)
                    if model.supportsTakeFiles || reviewStore != nil {
                        SpeaklyMoreOptions(text("Tùy chọn khác", "More options"), identifier: "today.more") {
                            if model.supportsTakeFiles {
                                LocalTakeFilesControls(model: model, english: english)
                            }
                            if reviewStore != nil {
                                Button {
                                    let line = session.current
                                    newCard = ReviewCard(id: UUID().uuidString.lowercased(), front: line.english,
                                                         back: line.vietnamese, source: line.id)
                                } label: {
                                    Label(text("Tạo thẻ từ câu này", "Create flashcard"),
                                          systemImage: "rectangle.stack.badge.plus")
                                        .frame(minHeight: 44)
                                }
                                .foregroundStyle(SpeaklyWeb.accentDark)
                                .disabled(model.mode != .idle)
                                .accessibilityIdentifier("today.card")
                            }
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(.top, compact ? 8 : 16).padding(.bottom, 14)
                .padding(.horizontal, 14)
            }
            .clipShape(RoundedRectangle(cornerRadius: SpeaklyWeb.cardRadius, style: .continuous))
            .speaklyPanel()

            VStack(alignment: .leading, spacing: 7) {
                Label(text("Mẹo phát âm", "Pronunciation tip"), systemImage: "lightbulb")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(SpeaklyWeb.accentDark)
                Text(english ? session.current.tipEN : session.current.tipVI).font(.callout)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .speaklyPanel()
        }
    }

    private func practiceNotes(_ session: Practice) -> some View {
        VStack(spacing: 6) {
            if let issue = model.problem {
                errorNote(issue)
            } else if model.importFailed {
                // A file can be chosen from the mic-denied note while More options is closed.
                Text(text("Chưa mở được bản thu. Hãy chọn tệp âm thanh ngắn, rõ tiếng.",
                          "Could not open that recording. Choose a short, audible audio file."))
                    .font(.callout).foregroundStyle(SpeaklyWeb.danger)
            } else if model.stoppedAtLimit && model.hasTake {
                Text(text("Đã dừng ở giới hạn 45 giây.", "Stopped at the 45-second limit."))
                    .font(.callout)
            }
            if session.step == .compare {
                Label(text("So hai bản: nhấn âm và âm cuối đã giống chưa?",
                           "Compare both: do the stress and final sounds match?"),
                      systemImage: "ear")
                    .font(.callout)
            }

        }
    }

    private func prompt(_ line: Prompt, compact: Bool) -> some View {
        VStack(spacing: compact ? 6 : 8) {
            if model.wordPlaybackAvailable {
                PracticeWordFlow(lineWidth: type > .large ? nil : (compact ? 292 : 236)) {
                    ForEach(Array(PracticeWordToken.inSentence(line.english).enumerated()), id: \.offset) { index, token in
                        if let spoken = token.spoken {
                            Button {
                                if model.playingWordIndex == index {
                                    model.stopPlayback()
                                } else {
                                    model.playWord(at: index, pace: reviewStore?.page?.pace ?? .normal)
                                }
                            } label: {
                                Text(verbatim: token.display)
                                    .underline(true, pattern: .dot,
                                               color: model.playingWordIndex == index ? SpeaklyWeb.accent : SpeaklyWeb.lineStrong)
                                    .foregroundStyle(model.playingWordIndex == index ? SpeaklyWeb.accentDark : SpeaklyWeb.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(model.mode != .idle && model.playingWordIndex != index)
                            .accessibilityLabel(model.playingWordIndex == index
                                ? text("Dừng nghe từ \(spoken)", "Stop word \(spoken)")
                                : text("Nghe từ \(spoken)", "Listen to word \(spoken)"))
                            .accessibilityIdentifier("today.word.\(index)")
                        } else {
                            Text(verbatim: token.display)
                        }
                    }
                }
                .font(.system(size: preferredPromptSize * (line.english.count > 60 ? 0.91 : 1),
                              weight: .regular, design: .serif))
                .background {
                    // The whole sentence remains available to VoiceOver and existing reading
                    // tests; individually focusable word buttons sit in front of it.
                    sentenceText(line, compact: compact)
                        .foregroundStyle(Color.clear)
                        .accessibilitySortPriority(1)
                        .allowsHitTesting(false)
                }
            } else {
                sentenceText(line, compact: compact).foregroundStyle(SpeaklyWeb.ink)
            }
            Text(verbatim: "/\(line.ipa)/")
                .font(.system(.footnote, design: .monospaced))
                .foregroundStyle(SpeaklyWeb.accentDark)
            Text(verbatim: line.vietnamese).font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
            if model.wordPlaybackAvailable && !compact {
                Text(text("Chạm vào một từ để nghe riêng từ đó.", "Tap a word to hear it on its own."))
                    .font(.footnote)
                    .foregroundStyle(SpeaklyWeb.muted)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func sentenceText(_ line: Prompt, compact: Bool) -> some View {
        Text(verbatim: line.english)
            .font(.system(line.english.count > 40 ? .title3 : .title, design: .serif, weight: .regular))
            .lineSpacing(compact ? 5 : 8)
            .accessibilityIdentifier("lesson.prompt")
            #if DEBUG && targetEnvironment(simulator)
            .accessibilityValue(ProcessInfo.processInfo.arguments.contains("-uiTesting")
                ? (model.lastPersistedPosition == model.practice?.position ? "committed" : "pending") : "")
            #endif
    }

    private func sampleControls(_ step: Step) -> some View {
        let playing = model.mode == .sample || model.mode == .replay
        let primary = step == .listen || playing
        let layout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button {
                sampleHighlighted = false
                if playing { model.stopPlayback() }
                else { model.play(own: false, pace: reviewStore?.page?.pace ?? .normal) }
            } label: {
                Label(playing ? text("Dừng phát", "Stop playback") : text("Nghe mẫu", "Listen to example"),
                      systemImage: playing ? "stop.fill" : "speaker.wave.2")
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 15)
                    .frame(minWidth: 128, minHeight: 44)
                    .foregroundStyle(primary ? SpeaklyWeb.nightInk : SpeaklyWeb.accentDark)
                    .background(primary ? SpeaklyWeb.brandFill : SpeaklyWeb.accentSoft,
                                in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!playing && model.mode != .idle)
            .accessibilityFocused($sampleFocused)
            .accessibilityIdentifier(playing ? "audio.cancel" : "audio.sample")
            .overlay {
                if sampleHighlighted {
                    RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous).strokeBorder(SpeaklyWeb.accentDark, lineWidth: 2)
                        .padding(-3).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            SamplePacePicker(model: model, english: english, compact: true)
        }
    }

    private func recorder(compact: Bool) -> some View {
        let diameter: CGFloat = compact ? 56 : 66
        return VStack(spacing: compact ? 6 : 12) {
            if model.mode == .processing || model.mode == .requesting {
                ProgressView(text("Đang chuẩn bị âm thanh…", "Preparing audio…"))
                    .frame(minHeight: 74)
            } else {
                let live = model.mode == .recording
                let recordLabel = live ? text("Dừng ghi", "Stop recording")
                    : model.hasTake ? text("Ghi lại", "Try again") : text("Ghi âm", "Record")
                let useAccent = live || model.practice?.step == .speak || model.problem == .silent
                let foreground = live && scheme == .dark ? SpeaklyWeb.night
                    : useAccent ? SpeaklyWeb.nightInk : SpeaklyWeb.accentDark
                HStack(spacing: compact ? 15 : 24) {
                    if !type.isAccessibilitySize { PracticeWave(model: model, reversed: false, compact: compact) }
                    Button {
                        if live { model.stop() } else { model.record() }
                    } label: {
                        Image(systemName: live ? "stop.fill" : "mic")
                            .font(.title2.weight(.medium))
                            .frame(width: diameter, height: diameter)
                            .foregroundStyle(foreground)
                            .background(live ? SpeaklyWeb.danger : useAccent ? SpeaklyWeb.brandFill : SpeaklyWeb.surface,
                                        in: Circle())
                            .overlay { Circle().strokeBorder(SpeaklyWeb.brandFill, lineWidth: 2) }
                            .padding(7)
                            .background(live ? SpeaklyWeb.dangerSoft : SpeaklyWeb.accentSoft, in: Circle())
                            .overlay { Circle().strokeBorder(SpeaklyWeb.accentLine) }
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!live && model.mode != .idle)
                    .accessibilityLabel(recordLabel)
                    .accessibilityValue(live ? text("\(model.seconds) giây", "\(model.seconds) seconds") : "")
                    .accessibilityIdentifier(live ? "audio.finish" : "audio.record")
                    if !type.isAccessibilitySize { PracticeWave(model: model, reversed: true, compact: compact) }
                }
                HStack(spacing: 2) {
                    Text(live ? recordLabel + " · \(model.seconds)/45 s"
                         : model.hasTake ? recordLabel : text("Nhấn để ghi âm", "Press to record"))
                        .font(.system(.footnote, design: .monospaced, weight: .medium))
                        .foregroundStyle(live ? SpeaklyWeb.danger : SpeaklyWeb.muted)
                        .accessibilityHidden(true)
                    if !live {
                        SpeaklyInfoButton(text("Về bản ghi", "About recordings"),
                                          message: text("Xử lý trên máy, tối đa 45 giây. Bản thu chỉ được gửi khi bạn xác nhận, và mất khi chuyển câu hoặc thoát hẳn.",
                                                        "Processed on this device, up to 45 seconds. A take is sent only after you confirm, and is removed when you change sentences or quit."),
                                          identifier: "today.recording.info")
                    }
                }
            }
            if model.hasTake {
                Button { model.play(own: true) } label: {
                    Label(text("Nghe bản của tôi", "Play my recording"), systemImage: "play.fill")
                }
                .buttonStyle(SpeaklyStepButtonStyle(primary: model.practice?.step == .replay))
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
        case .interrupted where model.keptInterruptedTake:
            message = text("Bản thu dừng vì âm thanh bị gián đoạn. Phần bạn đã nói vẫn được giữ.",
                           "Recording stopped because audio was interrupted. What you said is kept.")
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
        // The code goes to Diagnostics, not on screen. UI tests read it from the value.
        return VStack(spacing: 8) {
            Text(message)
                .font(.callout).foregroundStyle(SpeaklyWeb.danger)
                .accessibilityIdentifier("audio.issue")
                #if DEBUG && targetEnvironment(simulator)
                .accessibilityValue(ProcessInfo.processInfo.arguments.contains("-uiTesting") ? issue.rawValue : "")
                #endif
            if issue == .microphoneDenied {
                HStack(spacing: 8) {
                    if let settings = URL(string: UIApplication.openSettingsURLString) {
                        Button(text("Mở Cài đặt", "Open Settings")) { openURL(settings) }
                            .buttonStyle(SpeaklyPrimaryButtonStyle())
                            .accessibilityIdentifier("audio.issue.settings")
                    }
                    if model.supportsTakeFiles {
                        Button(text("Dùng tệp ghi âm", "Use a recording file")) { pickingTake = true }
                            .buttonStyle(SpeaklySecondaryButtonStyle())
                            .disabled(model.mode != .idle)
                            .accessibilityIdentifier("audio.issue.file")
                    }
                }
            }
        }
    }

    private func navigation(_ session: Practice) -> some View {
        let end = session.index + 1 == session.lesson.lines.count
        let layout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 5))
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
                if let onToggleBookmark {
                    Button(action: onToggleBookmark) {
                        HStack(spacing: 5) {
                            Image(systemName: isBookmarked ? "bookmark.fill" : "bookmark")
                            if type.isAccessibilitySize {
                                Text(isBookmarked ? text("Đã lưu", "Saved") : text("Lưu câu", "Save"))
                            }
                        }
                            .foregroundStyle(isBookmarked ? SpeaklyWeb.accentDark : SpeaklyWeb.muted)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!canBookmark)
                    .accessibilityLabel(isBookmarked ? text("Bỏ lưu", "Remove bookmark") : text("Lưu câu", "Bookmark"))
                    .accessibilityIdentifier("sentence.save")
                }
                if !type.isAccessibilitySize { Spacer(minLength: 2) }
                Button { model.navigate(back: false) } label: {
                    HStack(spacing: 5) {
                        Text(end ? text("Hoàn thành bài", "Finish lesson") : text("Câu tiếp", "Next sentence"))
                        Image(systemName: "arrow.right").accessibilityHidden(true)
                    }
                }
                .buttonStyle(SpeaklyStepButtonStyle(primary: session.step == .compare))
                .accessibilityIdentifier("lesson.next")
            }
        }
        .disabled(model.mode != .idle)
    }

    private func completion(_ session: Practice) -> some View {
        let total = session.lesson.lines.count
        let recorded = session.lesson.lines.filter { model.recordedLines.contains($0.id) }.count
        return VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "checkmark.seal.fill").font(.largeTitle).foregroundStyle(SpeaklyWeb.emerald)
                .accessibilityHidden(true)
            // Only claim completion when the learner actually recorded in this pass.
            SpeaklyDisplay(recorded > 0 ? text("Hoàn thành bài", "Lesson complete")
                                        : text("Đã đến cuối bài", "End of lesson"), style: .title)
                .accessibilityAddTraits(.isHeader)
            Text(english ? session.lesson.titleEN : session.lesson.titleVI)
            if recorded > 0 {
                Text(text("\(total) câu · \(recorded) câu đã ghi âm", "\(total) sentences · \(recorded) recorded"))
                    .font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
                    .accessibilityIdentifier("lesson.summary")
            }
            if let onShortcut {
                Button { onShortcut(.nextTopic) } label: {
                    Label(text("Học chủ đề tiếp theo", "Next topic"), systemImage: "arrow.right.circle")
                }
                .buttonStyle(SpeaklyPrimaryButtonStyle())
                .accessibilityIdentifier("lesson.nextTopic")
                Button { onShortcut(.fiveMinute) } label: {
                    Label(text("Luyện nhanh 5 phút", "5-minute practice"), systemImage: "timer")
                }
                .buttonStyle(SpeaklySecondaryButtonStyle())
                .accessibilityIdentifier("lesson.fiveMinute")
            }
            Button { model.navigate(back: false) } label: {
                Label(text("Luyện lại bài này", "Practice again"), systemImage: "repeat")
            }
            .buttonStyle(SpeaklyStepButtonStyle(primary: onShortcut == nil))
            .accessibilityIdentifier("lesson.restart")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .speaklyPanel()
    }
}
#endif
