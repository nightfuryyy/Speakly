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

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.speaklyAISettingsEpoch) private var aiEpoch
    @State private var ai = AIState()
    @State private var question = ""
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

    private enum Anchor: Hashable { case composer, reply }
    private enum Reply {
        case local(question: String, text: String)
        case draft(question: String, value: StudioDraft)
        case answer(question: String, content: StudioGuide.Answer, provider: AIVendor)
    }

    public init(english: Bool, client: (any AIClient)?, context: StudioGuide.Context? = nil,
                openDraft: @escaping @MainActor (StudioDraft) -> Void,
                openSettings: @escaping @MainActor () -> Void) {
        self.english = english
        self.client = client
        self.context = context
        self.openDraft = openDraft
        self.openSettings = openSettings
    }

    private func copy(_ vi: String, _ en: String) -> String { english ? en : vi }

    public var body: some View {
        // Do not relocate the text field as the keyboard animates. In landscape and
        // accessibility sizes the whole panel scrolls; otherwise the composer remains
        // directly above the safe area (including the system keyboard).
        let inline = verticalSizeClass == .compact || type.isAccessibilitySize
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                if !inline { modeStrip }
                GeometryReader { region in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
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
                            if !inline { Spacer(minLength: 0) }
                            examples
                            VStack(alignment: .leading, spacing: 6) { privacyNotice }
                                .font(.footnote)
                                .foregroundStyle(SpeaklyWeb.muted)
                                .tint(SpeaklyWeb.accentDark)
                        }
                        .padding(14)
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
        }
        .speaklyPage()
        .navigationTitle(copy("Trợ lý ảo", "Assistant"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(SpeaklyWeb.night, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .task(id: aiEpoch) {
            if let client { ai = await client.snapshot() }
        }
        .onChange(of: question) { _, _ in
            if lastReply != nil { previousReply = true }
        }
        .onDisappear { if pending != nil { cancel(announce: false) } }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background && pending != nil { cancel(announce: false) }
        }
    }

    private func scroll(to anchor: Anchor, using proxy: ScrollViewProxy) {
        if reduceMotion { proxy.scrollTo(anchor, anchor: .top) }
        else { withAnimation(.easeOut(duration: 0.16)) { proxy.scrollTo(anchor, anchor: .top) } }
    }

    private var modeStrip: some View {
        let mode = ai.textReady && client != nil
            ? copy("AI đã sẵn sàng", "AI available") : copy("Hướng dẫn trên máy", "On-device guide")
        let page = context?.page.label(english: english) ?? "Speakly"
        return Text(page + " · " + mode)
            .font(.system(.footnote, design: .monospaced))
            .foregroundStyle(SpeaklyWeb.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(SpeaklyWeb.surfaceMuted)
            .overlay(alignment: .bottom) { Rectangle().fill(SpeaklyWeb.line).frame(height: 1) }
            .accessibilityIdentifier("assistant.mode")
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 7) {
            Label(copy("Bước gợi ý", "Suggested next step"), systemImage: "bubble.left.and.bubble.right")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(suggestion)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .speaklyPanel()
    }

    private var suggestion: String {
        switch context?.step {
        case .listening: return copy("Nghe câu mẫu một lượt, rồi ghi lại chính câu đó bằng giọng của bạn.",
                                    "Listen to the example once, then record the same sentence in your own voice.")
        case .readyToSpeak: return copy("Thử nói theo câu mẫu. Bạn có thể nghe lại hai bản để so sánh.",
                                        "Try the sentence yourself. You can replay both versions to compare.")
        case .reviewing: return copy("Nghe lại bản thu và câu mẫu, rồi chọn một chỗ bạn muốn nói lại.",
                                     "Listen to your take and the example, then pick one part you want to try again.")
        default: return copy("Chọn một câu hỏi bên dưới, hoặc cho mình biết bạn muốn luyện gì.",
                             "Choose a question below, or tell me what you’d like to practise.")
        }
    }

    private var examples: some View {
        VStack(alignment: .leading, spacing: 6) {
            SpeaklyEyebrow(copy("Gợi ý để bắt đầu", "Try asking"))
                .accessibilityAddTraits(.isHeader)
            example("Làm sao để lưu câu trong Luyện nói?", "How do I save a sentence in Speaking?")
            example("Phương pháp luyện nghe nào hiệu quả?", "How can I improve my listening?")
            example("Tạo 8 thành ngữ B1 về công việc", "Create 8 B1 idioms about work")
            example("Dịch từ resilient", "Define resilient")
        }.disabled(pending != nil)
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
                TextField(copy("Bạn cần giúp gì?", "What can I help with?"), text: $question, axis: .vertical)
                    .lineLimit(1...3)
                    .focused($editing)
                    .disabled(pending != nil)
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .frame(minHeight: 44)
                    .background(SpeaklyWeb.surface, in: RoundedRectangle(cornerRadius: 4))
                    .overlay {
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(editing ? SpeaklyWeb.accent : SpeaklyWeb.muted, lineWidth: editing ? 2 : 1)
                            .allowsHitTesting(false)
                    }
                    .accessibilityLabel(copy("Hỏi về cách học hoặc sử dụng Speakly", "Ask about learning or using Speakly"))
                    .accessibilityIdentifier("assistant.question")
                if pending != nil {
                    Button(role: .cancel) { cancel() } label: {
                        Image(systemName: "stop.fill").frame(minWidth: 44, minHeight: 44)
                            .background(SpeaklyWeb.accentSoft, in: RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain).foregroundStyle(SpeaklyWeb.accentDark)
                    .accessibilityLabel(copy("Dừng", "Stop"))
                    .accessibilityIdentifier("assistant.stop")
                } else {
                    Button {
                        editing = false
                        submit()
                    } label: {
                        Image(systemName: "paperplane.fill")
                            .font(.headline).frame(minWidth: 44, minHeight: 44)
                            .foregroundStyle(SpeaklyWeb.nightInk)
                            .background(SpeaklyWeb.brandFill, in: RoundedRectangle(cornerRadius: 4))
                    }
                    .buttonStyle(.plain)
                    .opacity(canAsk ? 1 : 0.52)
                    .disabled(!canAsk)
                    .accessibilityLabel(copy("Hỏi trợ lý", "Ask assistant"))
                    .accessibilityIdentifier("assistant.ask")
                }
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SpeaklyWeb.surface)
        .overlay(alignment: .top) { Rectangle().fill(SpeaklyWeb.line).frame(height: 1) }
    }

    private var canAsk: Bool {
        pending == nil && !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && question.utf16.count <= 500
    }

    @ViewBuilder private var privacyNotice: some View {
        if ai.textReady, client != nil {
            Text(copy(
                "Hướng dẫn và bản nháp có sẵn chạy trên máy. Nếu phải hỏi AI, nút Hỏi trợ lý chỉ gửi câu hỏi văn bản mới tới \(ai.textDestination), không gửi lịch sử hay bản ghi. Bỏ thông tin riêng tư trước khi gửi.",
                "Built-in help and drafts stay on this iPhone. When AI is needed, Ask assistant sends only the new question to \(ai.textDestination), not history or recordings. Leave out private details."
            ))
            if !ai.useManagedText, ai.destination == "openrouter.ai" { OpenRouterDisclosure(english: english) }
            if !ai.useManagedText, ai.textFallback {
                Text(copy("Cùng câu hỏi có thể được gửi tới Groq nếu dịch vụ chính gặp lỗi và cài đặt của bạn cho phép.",
                          "The same question may go to Groq if the primary provider is unavailable and your settings allow it."))
            }
        } else {
            Text(copy("Hướng dẫn dùng app, phương pháp luyện và bản nháp bài luyện vẫn dùng được khi chưa bật AI.",
                      "Usage guides, practice tips, and exercise drafts still work without AI."))
            if client != nil {
                Button(action: openSettings) {
                    Text(copy("Mở Cài đặt AI", "Open AI settings"))
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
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
                                         : copy("Mở bản nháp", "Open draft")) { openDraft(draft) }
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
            .background(SpeaklyWeb.brandFill, in: RoundedRectangle(cornerRadius: 6))
            .padding(.leading, 12)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private func example(_ vi: String, _ en: String) -> some View {
        let value = copy(vi, en)
        return Button {
            question = value
            editing = false
            exampleEvent &+= 1
        } label: {
            Text(value).font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 9).padding(.vertical, 6)
                .foregroundStyle(SpeaklyWeb.accentDark)
                .background(SpeaklyWeb.accentSoft, in: RoundedRectangle(cornerRadius: 4))
                .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(SpeaklyWeb.accent.opacity(0.22)) }
                .frame(minHeight: 44, alignment: .center)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(value)
    }

    private func submit() {
        guard pending == nil else { return }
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
