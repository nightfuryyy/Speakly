#if os(iOS)
import Accessibility
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

@MainActor
public struct NativeAssistantScreen: View {
    private let english: Bool
    private let client: (any AIClient)?
    private let context: StudioGuide.Context?
    private let openDraft: @MainActor (StudioDraft) -> Void
    private let openSettings: @MainActor () -> Void
    private let onClose: (@MainActor () -> Void)?
    private let onLocateSample: (@MainActor () -> Void)?
    private let dictation: (any SpeechDictation)?
    @State private var listening = false
    @State private var dictationIssue: String?
    @State private var dictationDenied = false
    /// Why listening ended without text. Not an error.
    @State private var dictationHint: String?

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.speaklyAISettingsEpoch) private var aiEpoch
    @State private var ai = AIState()
    @State private var question = ""
    @Binding private var draft: String
    @State private var pending: Task<Void, Never>?
    @State private var status: String?
    @State private var lastReply: Reply?
    @State private var previousReply = false

    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var editing: Bool
    @AccessibilityFocusState(for: .voiceOver) private var replyFocused: Bool
    @State private var replyEvent = 0
    @State private var exampleEvent = 0
    @State private var showExamples = false
    private static let partial = PresentationDetent.fraction(0.64)
    @State private var detent = NativeAssistantScreen.partial
    /// Large text and landscape cannot fit the lesson and the assistant together.
    private var needsRoom: Bool { type.isAccessibilitySize || verticalSizeClass == .compact }
    @AccessibilityFocusState(for: .voiceOver) private var headerFocused: Bool

    private enum Anchor: Hashable { case composer, reply, examples }
    private enum Reply {
        case local(question: String, text: String)
        case draft(question: String, value: StudioDraft)
        case answer(question: String, content: StudioGuide.Answer, provider: AIVendor)
    }

    public init(english: Bool, client: (any AIClient)?, context: StudioGuide.Context? = nil,
                openDraft: @escaping @MainActor (StudioDraft) -> Void,
                openSettings: @escaping @MainActor () -> Void,
                onClose: (@MainActor () -> Void)? = nil,
                onLocateSample: (@MainActor () -> Void)? = nil,
                draft: Binding<String> = .constant(""),
                dictation: (any SpeechDictation)? = nil) {
        _draft = draft
        _question = State(initialValue: draft.wrappedValue)
        self.dictation = dictation
        self.english = english
        self.client = client
        self.context = context
        // The shared microphone must not stay open under a sheet presented from here.
        self.openDraft = { draft in dictation?.stop(); openDraft(draft) }
        self.openSettings = { dictation?.stop(); openSettings() }
        self.onClose = onClose
        self.onLocateSample = onLocateSample
    }

    private func copy(_ vi: String, _ en: String) -> String { english ? en : vi }
    /// Closing would lose a typed question, a reply or a request in progress.
    private var hasContent: Bool {
        pending != nil || listening || hasReplyWorthKeeping
            || !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// A built-in tip is one tap away again; an AI answer or a draft is not.
    private var hasReplyWorthKeeping: Bool {
        switch lastReply {
        case nil, .local: false
        case .draft, .answer: true
        }
    }

    private func stopListening() {
        guard listening else { return }
        listening = false
        dictation?.stop()
    }

    public var body: some View {
        Group {
            if let onClose {
                panel
                    .background(SpeaklyWeb.canvas)
                    .accessibilityElement(children: .contain)
                    .accessibilityAction(.escape) { close(onClose) }
                    .task { headerFocused = true; draft = "" }
                    .presentationDetents(needsRoom ? [.large] : [Self.partial, .large], selection: $detent)
                    .presentationDragIndicator(needsRoom ? .hidden : .visible)
                    .presentationBackground(SpeaklyWeb.canvas)
                    // A stray swipe must not throw away a question or a reply; the close button still works.
                    .interactiveDismissDisabled(hasContent)
                    .onChange(of: editing) { _, typing in if typing { detent = .large } }
                    .onChange(of: needsRoom, initial: true) { _, needed in if needed { detent = .large } }
            } else {
                panel
                    .speaklyPage()
                    .navigationTitle(copy("Trợ lý ảo", "Assistant"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbarBackground(SpeaklyWeb.night, for: .navigationBar)
                    .toolbarBackground(.visible, for: .navigationBar)
                    .toolbarColorScheme(.dark, for: .navigationBar)
            }
        }
        .task(id: aiEpoch) {
            if let client { ai = await client.snapshot() }
        }
        // Editing by hand wins over words the recognizer is still finishing.
        .onChange(of: editing) { _, typing in
            if typing { stopListening(); dictationHint = nil }
        }
        .onChange(of: question) { _, _ in
            if lastReply != nil { previousReply = true }
        }
        .onDisappear {
            if pending != nil { cancel(announce: false) }
            if listening { dictation?.stop() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background && pending != nil { cancel(announce: false) }
            if phase == .background && listening { dictation?.stop() }
        }
    }

    private var panel: some View {
        // Never recreate the editor while the keyboard is animating. On accessibility
        // sizes and short landscape the same input is scrollable instead.
        let inline = verticalSizeClass == .compact || type.isAccessibilitySize
        return ScrollViewReader { proxy in
            VStack(spacing: 0) {
                if let onClose { panelHeader(onClose) }
                if !inline { modeStrip }
                GeometryReader { region in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 6) {
                            if inline {
                                modeStrip
                                composer.id(Anchor.composer)
                            }
                            VStack(alignment: .leading, spacing: 8) {
                                if let status {
                                    Text(status)
                                        .font(.callout)
                                        .foregroundStyle(SpeaklyWeb.accentDark)
                                        .accessibilityIdentifier("assistant.status")
                                }
                                if let lastReply { replySection(lastReply) } else { welcome }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(Anchor.reply)
                            if !inline { Spacer(minLength: 12) }
                            examples.id(Anchor.examples)
                            VStack(alignment: .leading, spacing: 4) { privacyNotice }
                                .font(.footnote)
                                .foregroundStyle(SpeaklyWeb.muted)
                                .tint(SpeaklyWeb.accentDark)
                        }
                        .padding(.horizontal, 14).padding(.vertical, 12)
                        .frame(maxWidth: 600, minHeight: region.size.height, alignment: .topLeading)
                        .frame(maxWidth: .infinity)
                    }
                    .scrollDismissesKeyboard(.interactively)
                }
                if !inline { composer }
            }
            .onChange(of: replyEvent) { _, _ in
                scroll(to: .reply, using: proxy)
                if status == nil { replyFocused = true }
            }
            .onChange(of: exampleEvent) { _, _ in
                if inline { scroll(to: .composer, using: proxy) }
            }
            .onChange(of: showExamples) { _, open in
                if open { scroll(to: .examples, using: proxy) }
            }
        }
    }

    private func panelHeader(_ dismiss: @escaping @MainActor () -> Void) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "cpu")
                .font(.title3).foregroundStyle(SpeaklyWeb.nightInk)
                .accessibilityHidden(true)
            Text(copy("Trợ lý Speakly", "Speakly Assistant"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SpeaklyWeb.nightInk)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($headerFocused)
                .accessibilityIdentifier("assistant.header")
            Button { clearConversation() } label: {
                Image(systemName: "trash").frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(copy("Xóa cuộc trò chuyện", "Clear conversation"))
            .accessibilityIdentifier("assistant.clear")
            Button { close(dismiss) } label: {
                Image(systemName: "xmark").frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel(copy("Đóng trợ lý", "Close assistant"))
            .accessibilityIdentifier("assistant.close")
        }
        .font(.subheadline)
        .foregroundStyle(SpeaklyWeb.nightMuted)
        .padding(.leading, 14).padding(.trailing, 9)
        .padding(.top, 12).padding(.bottom, 5)
        .background(SpeaklyWeb.night)
    }

    private func close(_ dismiss: @MainActor () -> Void) {
        editing = false
        if pending != nil { cancel(announce: false) }
        dismiss()
    }

    private func clearConversation() {
        if pending != nil { cancel(announce: false) }
        if listening { dictation?.stop() }
        dictationHint = nil
        editing = false
        lastReply = nil
        question = ""
        status = nil
        previousReply = false
        showExamples = false
        replyEvent &+= 1
        headerFocused = true
    }

    private func scroll(to anchor: Anchor, using proxy: ScrollViewProxy) {
        if reduceMotion { proxy.scrollTo(anchor, anchor: .top) }
        else { withAnimation(.easeOut(duration: 0.16)) { proxy.scrollTo(anchor, anchor: .top) } }
    }

    private var modeStrip: some View {
        let studying = context?.page == .today || context?.page == .speaking
        let page = context?.page.label(english: english) ?? "Speakly"
        let phase = studying && context?.step != .ready
            ? copy("Đang luyện", "Practising") : copy("Sẵn sàng", "Ready")
        return (Text(page + " ").bold() + Text("· " + phase))
            .font(.system(.caption, design: .monospaced))
            .foregroundStyle(SpeaklyWeb.ink)
            .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
            .padding(.horizontal, 14)
            .background(SpeaklyWeb.surfaceMuted)
            .overlay(alignment: .bottom) { Rectangle().fill(SpeaklyWeb.line).frame(height: 1) }
            .accessibilityIdentifier("assistant.mode")
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(copy("Bước gợi ý", "Suggested next step"))
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Text(suggestion).font(.subheadline)
            Button {
                showLocalTip(query: copy("Tôi nên học gì tiếp?", "What should I learn next?"), tip: suggestion)
            } label: {
                Text(copy("Tôi nên học gì tiếp?", "What should I learn next?"))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(SpeaklyWeb.accentDark)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(pending != nil)
            .accessibilityIdentifier("assistant.tip.next")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .speaklyPanel()
    }

    private struct QuickTip {
        let key: String
        let title: String
        let icon: String
        let reply: String
        var id: String { "assistant.tip." + key }
    }

    private var isSpeakingPage: Bool { context?.page == .today || context?.page == .speaking }

    private var suggestion: String {
        if isSpeakingPage {
            return copy(
                "Nếu có 5 phút, vào Ôn tập → Luyện 5 phút: nghe mẫu, nói lại rồi tự đáp một câu không nhìn mẫu.",
                "If you have five minutes, open Review → Practise for 5 minutes. Listen, repeat, then answer without looking."
            )
        }
        return tips.first.reply
    }

    private var tips: (first: QuickTip, second: QuickTip) {
        // Every quick tip uses fixed, local text. A tab name or a tap here must
        // never be turned into an AI request or start playback/recording.
        switch context?.page {
        case .today, .speaking:
            return (
                QuickTip(key: "locate", title: copy("Nghe mẫu", "Listen to sample"), icon: "location.viewfinder",
                         reply: copy("Ở Hôm nay, chọn một câu rồi bấm Nghe mẫu ngay dưới câu tiếng Anh.",
                                     "In Today, select a sentence, then choose Listen to example below it.")),
                QuickTip(key: "words", title: copy("Luyện từng từ thế nào?", "How do I practise words?"), icon: "questionmark.circle",
                         reply: copy("Nghe câu mẫu một lượt. Thử nói chậm từ khó, sau đó ghép từ đó vào cả câu và nghe lại bản thu.",
                                     "Listen to the full sentence once. Say the difficult word slowly, then use it in the full sentence and play back your take."))
            )
        case .library:
            return (
                QuickTip(key: "library.find", title: copy("Tìm và lọc bài", "Find and filter lessons"), icon: "magnifyingglass",
                         reply: copy("Dùng ô Tìm trong Kho bài để tìm theo câu tiếng Anh, nghĩa tiếng Việt, chủ đề hoặc tên bài.",
                                     "Use Search the library to find a lesson by English text, Vietnamese meaning, topic, or title.")),
                QuickTip(key: "library.contents", title: copy("Kho bài có gì?", "What’s in the Library?"), icon: "questionmark.circle",
                         reply: copy("Kho bài có bài luyện nói, hội thoại, bài đọc, phim, bài hát và nghe chép. Hãy chọn một nhóm rồi mở một bài.",
                                     "The Library has speaking lessons, conversations, reading, films, songs and dictation. Choose a group, then open an exercise."))
            )
        case .review:
            return (
                QuickTip(key: "review.start", title: copy("Ôn câu đã lưu", "Review saved sentences"), icon: "bookmark",
                         reply: copy("Chọn Ôn câu đã lưu. Đọc nghĩa tiếng Việt, thử nhớ câu tiếng Anh rồi mới bấm Xem đáp án.",
                                     "Choose Review saved sentences. Read the Vietnamese meaning, recall the English, then reveal the answer.")),
                QuickTip(key: "review.schedule", title: copy("Khi nào cần ôn lại?", "When should I review?"), icon: "questionmark.circle",
                         reply: copy("Ôn các câu và thẻ đã đến hạn trước. Sau khi xem đáp án, chọn mức độ để Speakly cập nhật lịch ôn.",
                                     "Review due sentences and cards first. After revealing an answer, grade it to update the next review date."))
            )
        case .progress:
            return (
                QuickTip(key: "progress.stats", title: copy("Thống kê", "Statistics"), icon: "chart.bar",
                         reply: copy("Tiến độ cho thấy Ngày liên tiếp, Lượt luyện nói và Câu đã luyện. Chạm một chủ đề để tiếp tục bài.",
                                     "Progress shows your day streak, speaking turns and sentences practised. Tap a topic to resume practising.")),
                QuickTip(key: "progress.streak", title: copy("Chuỗi ngày tính thế nào?", "How is my streak counted?"), icon: "questionmark.circle",
                         reply: copy("Chuỗi dựa trên số ngày luyện nói liên tiếp theo giờ địa phương. Nếu hôm nay chưa luyện, chuỗi đến hôm qua vẫn hiện.",
                                     "A streak counts consecutive local days of speaking practice. If you haven’t practised today, the streak through yesterday still appears."))
            )
        case .advanced:
            return (
                QuickTip(key: "advanced.start", title: copy("Bài luyện nâng cao", "Advanced exercises"), icon: "list.bullet",
                         reply: copy("Trong Nâng cao, chọn một thẻ ở Luyện nghe hoặc Luyện nói. Thử Nghe chép chỗ dễ sót để bắt đầu.",
                                     "In Advanced, select a Listening or Speaking card. Try Catch missing words to start.")),
                QuickTip(key: "advanced.contents", title: copy("Bài luyện nâng cao có gì?", "What’s in Advanced?"), icon: "questionmark.circle",
                         reply: copy("Có ba bài nghe: nghe chép chỗ dễ sót, nghe ý chính và chi tiết, phân biệt âm. Ba bài nói là nhắc theo cụm và Shadowing, kể lại 4–3–2, và hội thoại tìm thông tin thiếu.",
                                     "Three listening exercises cover missing words, main ideas and details, and sound contrasts. Speaking offers echo and shadow, retell 4–3–2, and finding missing information."))
            )
        case .studio:
            return (
                QuickTip(key: "studio.choose", title: copy("Chọn dạng bài", "Choose an exercise type"), icon: "list.bullet",
                         reply: copy("Chọn dạng bài, chủ đề và trình độ. Xem lại yêu cầu trước khi bấm Tạo bài.",
                                     "Choose the exercise type, topic and level. Check the request before selecting Generate.")),
                QuickTip(key: "studio.draft", title: copy("Bản nháp là gì?", "What is a draft?"), icon: "questionmark.circle",
                         reply: copy("Bản nháp chỉ chuẩn bị yêu cầu để bạn xem lại. Mở bản nháp không gửi yêu cầu tạo bài.",
                                     "A draft prepares the request for your review. Opening it does not send a generation request."))
            )
        case .pronunciation:
            return (
                QuickTip(key: "pronunciation.ipa", title: copy("Luyện IPA", "Practise IPA"), icon: "waveform",
                         reply: copy("Chọn một cặp âm trong Luyện IPA. Nghe phân biệt rồi đọc từng từ để tự so sánh.",
                                     "Choose a pair in IPA practice. Listen for the difference, then say each word and compare.")),
                QuickTip(key: "pronunciation.words", title: copy("Từ dễ nhầm", "Tricky words"), icon: "questionmark.circle",
                         reply: copy("Mở Từ dễ nhầm để nghe một từ trong cụm và trong câu. Nghe lại âm hoặc trọng âm bạn hay nhầm.",
                                     "Open Tricky words to hear a word in a phrase and a sentence. Replay the sound or stress you mix up."))
            )
        case .settings:
            return (
                QuickTip(key: "settings.ai", title: copy("Cài đặt AI", "AI settings"), icon: "gearshape",
                         reply: copy("Các bài có sẵn không cần bật AI. Nếu muốn dùng AI, xem nhà cung cấp và các lựa chọn trong Cài đặt AI.",
                                     "Built-in lessons work without AI. If you want AI, review the provider and options in AI settings.")),
                QuickTip(key: "settings.privacy", title: copy("Khi nào dữ liệu được gửi?", "When is data sent?"), icon: "questionmark.circle",
                         reply: copy("Hướng dẫn có sẵn không gửi dữ liệu. Đọc thông báo đích gửi trước khi dùng AI; chỉ gửi bản thu sau khi bạn xác nhận.",
                                     "Built-in help sends nothing. Check the destination before using AI, and confirm separately before sending a recording."))
            )
        case nil:
            return (
                QuickTip(key: "general.help", title: copy("Cách dùng Speakly", "Using Speakly"), icon: "book",
                         reply: copy("Kho bài có các bài luyện có sẵn. Ôn tập giữ câu bạn đã lưu và thẻ luyện.",
                                     "The Library contains built-in practice. Review holds your saved sentences and cards.")),
                QuickTip(key: "general.offline", title: copy("Dùng không cần AI", "Use without AI"), icon: "questionmark.circle",
                         reply: copy("Bạn vẫn có thể nghe mẫu, luyện nói và ôn tập bằng các bài có sẵn trên máy.",
                                     "You can still listen to examples, practise speaking and review lessons stored on the device."))
            )
        }
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 4) {
            if onClose != nil {
                let row = type > .large
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 5))
                    : AnyLayout(HStackLayout(alignment: .center, spacing: 5))
                row {
                    let shortcuts = tips
                    tipChip(shortcuts.first)
                    tipChip(shortcuts.second)
                    Button { showExamples.toggle() } label: {
                        Image(systemName: showExamples ? "chevron.up" : "ellipsis")
                            .foregroundStyle(SpeaklyWeb.accentDark)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(copy("Thêm câu hỏi gợi ý", "More example questions"))
                    .accessibilityValue(showExamples ? copy("Đã mở", "Expanded") : copy("Đã thu", "Collapsed"))
                    .accessibilityIdentifier("assistant.examples.more")
                }
            }
            if onClose == nil || showExamples {
                SpeaklyEyebrow(copy("Gợi ý để bắt đầu", "Try asking"))
                    .accessibilityAddTraits(.isHeader)
                example("Làm sao để lưu câu trong Luyện nói?", "How do I save a sentence in Speaking?")
                example("Phương pháp luyện nghe nào hiệu quả?", "How can I improve my listening?")
                example("Tạo 8 thành ngữ B1 về công việc", "Create 8 B1 idioms about work")
                example("Dịch từ resilient", "Define resilient")
            }
        }
        .disabled(pending != nil)
    }

    private func tipChip(_ tip: QuickTip) -> some View {
        Button {
            if tip.key == "locate", isSpeakingPage, let onLocateSample {
                editing = false
                draft = question
                onLocateSample()
            } else {
                showLocalTip(query: tip.title, tip: tip.reply)
            }
        } label: {
            Label(tip.title, systemImage: tip.icon)
                .font(.caption.weight(.semibold))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 7)
                .frame(minWidth: 44, minHeight: 30)
                .foregroundStyle(SpeaklyWeb.accentDark)
                .background(SpeaklyWeb.accentSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(SpeaklyWeb.accentLine).allowsHitTesting(false) }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(tip.id)
    }

    private func showLocalTip(query: String, tip: String) {
        guard pending == nil else { return }
        editing = false
        status = nil
        previousReply = false
        lastReply = .local(question: query, text: tip)
        announceReply()
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 5) {
            // Keep the actual destination beside Send even after the disclosure in the log
            // scrolls away. The provider receives nothing until the learner taps the button.
            if ai.textReady, client != nil {
                Text(copy("Nếu cần hỏi AI, chỉ gửi câu hỏi tới ", "If AI is needed, only this question goes to ") + ai.textDestination)
                    .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                    .accessibilityIdentifier("assistant.destination")
            }
            if listening {
                Label(copy("Đang nghe tiếng Anh… Chữ hiện trong ô câu hỏi, chạm lại để dừng.",
                           "Listening for English… Text appears in the field; tap again to stop."), systemImage: "waveform")
                    .font(.footnote).foregroundStyle(SpeaklyWeb.accentDark)
                    .accessibilityIdentifier("assistant.dictating")
            } else if let dictationIssue {
                Text(dictationIssue).font(.footnote).foregroundStyle(SpeaklyWeb.danger)
                    .accessibilityIdentifier("assistant.dictate.issue")
                if dictationDenied {
                    OpenAppSettingsButton(english: english, identifier: "assistant.dictate.settings")
                }
            } else if let dictationHint {
                Text(dictationHint).font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                    .accessibilityIdentifier("assistant.dictate.hint")
            }
            if question.utf16.count > 500 {
                Text(copy("Câu hỏi tối đa 500 ký tự.", "Questions can be up to 500 characters."))
                    .font(.footnote)
                    .foregroundStyle(SpeaklyWeb.danger)
                    .accessibilityIdentifier("assistant.question.invalid")
            }
            if pending != nil {
                HStack(spacing: 8) {
                    ProgressView().accessibilityHidden(true)
                    Text(copy("Đang chờ phản hồi…", "Waiting for a reply…")).font(.footnote)
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                let placeholder = copy("Bạn cần giúp gì?", "What can I help with?")
                TextField(placeholder, text: $question,
                          prompt: Text(placeholder).foregroundColor(SpeaklyWeb.muted), axis: .vertical)
                    .lineLimit(1...3)
                    .focused($editing)
                    .disabled(pending != nil)
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .frame(minHeight: 44)
                    .background(SpeaklyWeb.surface, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous)
                            .strokeBorder(editing ? SpeaklyWeb.accent : SpeaklyWeb.muted, lineWidth: editing ? 2 : 1)
                            .allowsHitTesting(false)
                    }
                    .accessibilityLabel(copy("Hỏi về cách học hoặc sử dụng Speakly", "Ask about learning or using Speakly"))
                    .accessibilityIdentifier("assistant.question")
                if let dictation, pending == nil {
                    Button { toggleDictation(dictation) } label: {
                        // The recognizer hears English only; say so before a Vietnamese speaker tries.
                        VStack(spacing: 0) {
                            Image(systemName: listening ? "stop.circle.fill" : "mic").font(.headline)
                            if !listening { Text(verbatim: "EN").font(.caption2.weight(.semibold)) }
                        }
                            .frame(minWidth: 44, minHeight: 44)
                            .foregroundStyle(listening ? SpeaklyWeb.danger : SpeaklyWeb.accentDark)
                            .background(SpeaklyWeb.accentSoft, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(listening ? copy("Dừng nói", "Stop dictation") : copy("Nói câu hỏi bằng tiếng Anh", "Speak your question in English"))
                    .accessibilityIdentifier("assistant.dictate")
                }
                if pending != nil {
                    Button(role: .cancel) { cancel() } label: {
                        Image(systemName: "stop.fill").frame(minWidth: 44, minHeight: 44)
                            .background(SpeaklyWeb.accentSoft, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
                    }
                    .buttonStyle(.plain).foregroundStyle(SpeaklyWeb.accentDark)
                    .accessibilityLabel(copy("Dừng", "Stop"))
                    .accessibilityIdentifier("assistant.stop")
                } else {
                    Button {
                        editing = false
                        if listening { dictation?.stop() }
                        submit()
                    } label: {
                        Image(systemName: "paperplane.fill")
                            .font(.headline).frame(minWidth: 44, minHeight: 44)
                            .foregroundStyle(SpeaklyWeb.nightInk)
                            .background(SpeaklyWeb.brandFill, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .opacity(canAsk ? 1 : 0.52)
                    .disabled(!canAsk)
                    .accessibilityLabel(copy("Hỏi trợ lý", "Ask assistant"))
                    .accessibilityIdentifier("assistant.ask")
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SpeaklyWeb.surface)
        .overlay(alignment: .top) { Rectangle().fill(SpeaklyWeb.line).frame(height: 1) }
    }

    /// On-device dictation fills the question; nothing is sent until the learner taps Ask.
    private func toggleDictation(_ dictation: any SpeechDictation) {
        if listening {
            dictation.finish()
            return
        }
        dictationIssue = nil
        dictationDenied = false
        dictationHint = nil
        editing = false
        let base = question.trimmingCharacters(in: .whitespacesAndNewlines)
        listening = true
        Task { @MainActor in
            do {
                try await dictation.start(onEvent: { event in
                    // Typing or choosing an example already ended this turn.
                    guard listening else { return }
                    switch event {
                    case .partial(let text), .final(let text):
                        if !text.isEmpty { question = base.isEmpty ? text : base + " " + text }
                        if case .final = event {
                            listening = false
                            if text.isEmpty {
                                dictationHint = copy("Chưa nghe rõ câu tiếng Anh nào. Nút này chỉ nghe tiếng Anh; bạn có thể gõ tiếng Việt.",
                                                     "Didn’t catch any English. You can try again, or type your question.")
                            }
                        }
                    case .interrupted:
                        listening = false
                        dictationHint = copy("Đã dừng nghe do âm thanh bị gián đoạn. Bạn có thể nói lại hoặc gõ.",
                                             "Stopped by an audio interruption. Speak again, or type.")
                    case .failed:
                        listening = false
                        dictationHint = copy("Chưa nhận dạng được. Nút này chỉ nghe tiếng Anh; bạn có thể gõ tiếng Việt.",
                                             "Recognition didn’t work this time. Try again, or type your question.")
                    case .cancelled:
                        listening = false
                    }
                })
            } catch is CancellationError {
                listening = false  // Stopped while iOS was still asking for permission.
            } catch {
                listening = false
                dictationDenied = (error as? SpeechDictationError) == .permission
                dictationIssue = dictationDenied
                    ? copy("Hãy cho phép micrô và nhận dạng giọng nói trong Cài đặt iOS.",
                           "Allow the microphone and speech recognition in iOS Settings.")
                    : copy("iPhone chưa nhận dạng được tiếng Anh ngoại tuyến. Bạn vẫn có thể gõ.",
                           "Offline English recognition isn't available on this iPhone. You can still type.")
            }
        }
    }

    private var canAsk: Bool {
        pending == nil && !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && question.utf16.count <= 500
    }

    @ViewBuilder private var privacyNotice: some View {
        if ai.textReady, client != nil {
            HStack(alignment: .firstTextBaseline) {
                Text(copy("Chỉ gửi câu hỏi mới tới \(ai.textDestination) khi bạn bấm Hỏi trợ lý.",
                          "Only the new question goes to \(ai.textDestination), when you tap Ask assistant."))
                Spacer(minLength: 0)
                SpeaklyInfoButton(copy("Về Trợ lý", "About the assistant"), message: copy(
                    "Hướng dẫn và bản nháp có sẵn chạy trên máy. Khi hỏi AI, Speakly không gửi lịch sử trò chuyện hay bản ghi. Bỏ thông tin riêng tư trước khi gửi.",
                    "Built-in help and drafts stay on this iPhone. Asking AI never sends chat history or recordings. Leave out private details."))
            }
            if !ai.useManagedText, ai.destination == "openrouter.ai" { OpenRouterDisclosure(english: english) }
            if !ai.useManagedText, ai.textFallback {
                Text(copy("Dự phòng Groq đang bật.", "Groq fallback is on."))
            }
        } else {
            Text(copy("Hướng dẫn dùng app, phương pháp luyện và bản nháp bài luyện vẫn dùng được khi chưa bật AI.",
                      "Usage guides, practice tips, and exercise drafts still work without AI."))
            if client != nil {
                Button {
                    editing = false
                    openSettings()
                } label: {
                    Text(copy("Mở Cài đặt AI", "Open AI settings"))
                        .font(.footnote.weight(.semibold))
                        .underline()
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(SpeaklyWeb.accentDark)
                .accessibilityIdentifier("assistant.settings")
            }
        }
    }

    @ViewBuilder private func replySection(_ reply: Reply) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SpeaklyEyebrow(previousReply ? copy("Phản hồi cho câu hỏi trước", "Reply to your previous question")
                                         : copy("Phản hồi", "Reply"))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(previousReply ? "assistant.reply.previous" : "assistant.reply.current")
                .accessibilityFocused($replyFocused)
            questionLabel(questionForReply(reply))
            VStack(alignment: .leading, spacing: 8) {
                switch reply {
                case .local(_, let text):
                    Text(copy("Hướng dẫn có sẵn", "Built-in help")).font(.system(.caption, design: .monospaced)).foregroundStyle(SpeaklyWeb.muted)
                    Text(verbatim: text)
                        .accessibilityIdentifier("assistant.reply.local")
                case .draft(_, let draft):
                    Text(copy("Đã soạn bản nháp, chưa gửi yêu cầu tạo bài.", "Draft prepared. Nothing was sent to generate it."))
                    let kind = draft.mode.title(english: english)
                    let count = draft.mode == .topic ? copy(" · \(draft.count) mục", " · \(draft.count) items") : ""
                    Text(kind + " · " + draft.level.rawValue + count)
                        .foregroundStyle(SpeaklyWeb.muted)
                        .accessibilityIdentifier("assistant.draft.summary")
                    if draft.mode == .topic && !StudioDraft.topicCountRange.contains(draft.count) {
                        Text(copy("Mở bản nháp để đổi số mục thành một số nguyên từ 1 đến 50.",
                                  "Open the draft to change the count to a whole number from 1 to 50."))
                            .foregroundStyle(SpeaklyWeb.muted)
                            .accessibilityIdentifier("assistant.draft.count.invalid")
                    }
                    Button(previousReply ? copy("Mở bản nháp trước", "Open previous draft")
                                         : copy("Mở bản nháp", "Open draft")) {
                            editing = false
                            openDraft(draft)
                        }
                        .buttonStyle(SpeaklySecondaryButtonStyle())
                        .accessibilityIdentifier("assistant.openDraft")
                case .answer(let q, let content, let provider):
                    Text(copy("Phản hồi AI · \(provider.title)", "AI reply · \(provider.title)"))
                        .font(.system(.caption, design: .monospaced)).foregroundStyle(SpeaklyWeb.muted)
                    Text(verbatim: content.text)
                    if let ipa = content.ipa {
                        Text(copy("IPA Anh–Mỹ do AI gợi ý: \(ipa)", "AI-suggested US IPA: \(ipa)"))
                            .accessibilityIdentifier("assistant.ipa")
                    } else if StudioGuide.expectsIPA(for: q) {
                        Text(copy("Chưa có phiên âm IPA phù hợp trong phản hồi này.",
                                  "There is no usable IPA in this reply."))
                            .foregroundStyle(SpeaklyWeb.muted)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(13)
            .speaklyPanel()
        }
    }

    private func questionForReply(_ value: Reply) -> String {
        switch value {
        case .local(let q, _), .draft(let q, _), .answer(let q, _, _): q
        }
    }

    private func questionLabel(_ value: String) -> some View {
        Text(verbatim: value)
            .foregroundStyle(SpeaklyWeb.nightInk)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(SpeaklyWeb.brandFill, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
            .padding(.leading, 12)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func example(_ vi: String, _ en: String) -> some View {
        let value = copy(vi, en)
        return Button {
            stopListening()
            dictationHint = nil
            question = value
            editing = false
            exampleEvent &+= 1
        } label: {
            Text(value).font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 9).padding(.vertical, 6)
                .foregroundStyle(SpeaklyWeb.accentDark)
                .background(SpeaklyWeb.accentSoft, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous).strokeBorder(SpeaklyWeb.accent.opacity(0.22)) }
                .frame(minHeight: 44, alignment: .center)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(value)
    }

    private func submit() {
        guard pending == nil else { return }
        dictationHint = nil
        let query = question.trimmingCharacters(in: .whitespacesAndNewlines)
        status = nil
        previousReply = lastReply != nil
        let local: StudioGuide.LocalReply
        do { local = try StudioGuide.local(query, english: english, context: context) }
        catch { showError(error); return }
        switch local {
        case .instruction(let text):
            lastReply = .local(question: query, text: text)
            previousReply = false
            announceReply()
        case .draft(let draft):
            lastReply = .draft(question: query, value: draft)
            previousReply = false
            announceReply()
        case .external:
            guard let client, ai.textReady else {
                notice(copy("Câu này cần AI. Hãy cấu hình nhà cung cấp, hoặc chọn một gợi ý có sẵn.",
                            "This question needs AI. Configure a provider, or choose one of the suggested usage questions."))
                return
            }
            let prompt: StudioTextPrompt
            // Current-page usage questions were answered locally. Never ship the local context.
            do { prompt = try StudioGuide.prompt(for: query, english: english) }
            catch { showError(error); return }
            let revision = ai.revision
            pending = Task { @MainActor in
                do {
                    let result = try await client.generate(system: prompt.system, user: prompt.user, revision: revision)
                    guard !Task.isCancelled else { return }
                    let answer = try StudioGuide.interpret(result.text, question: query)
                    lastReply = .answer(question: query, content: answer, provider: result.provider)
                    previousReply = false
                    announceReply()
                } catch {
                    if !Task.isCancelled { showError(error) }
                }
                if !Task.isCancelled {
                    let state = await client.snapshot()
                    if !Task.isCancelled { ai = state; pending = nil }
                }
            }
        }
    }

    private func cancel(announce: Bool = true) {
        pending?.cancel()
        pending = nil
        if announce { notice(copy("Đã dừng lượt hỏi.", "Question stopped.")) }
    }

    private func showError(_ error: any Error) {
        if let known = error as? AIFailure { notice(known.message(english: english)) }
        else if let known = error as? StudioIssue { notice(known.message(english: english)) }
        else { notice(copy("Chưa nhận được phản hồi. Hãy thử lại.", "No reply was received. Try again.")) }
    }

    private func notice(_ message: String) {
        status = message
        replyEvent &+= 1
        AccessibilityNotification.Announcement(message).post()
    }

    private func announceReply() {
        replyEvent &+= 1
        AccessibilityNotification.Announcement(copy("Đã có phản hồi.", "Reply ready.")).post()
    }
}
#endif
