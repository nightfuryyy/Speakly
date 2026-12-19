#if os(iOS)
import Accessibility
import Foundation
import SpeaklyCore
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
        Form {
            Section {
                TextField(copy("Hỏi về cách học hoặc sử dụng Speakly", "Ask about learning or using Speakly"),
                          text: $question, axis: .vertical)
                    .lineLimit(2...5)
                    .disabled(pending != nil)
                    .accessibilityIdentifier("assistant.question")
                if question.utf16.count > 500 {
                    Text(copy("Câu hỏi tối đa 500 ký tự.", "Questions can be up to 500 characters."))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("assistant.question.invalid")
                }
                Button(copy("Hỏi trợ lý", "Ask assistant")) { submit() }
                    .disabled(pending != nil || question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                              || question.utf16.count > 500)
                    .accessibilityIdentifier("assistant.ask")
                if pending != nil {
                    ProgressView(copy("Đang chờ phản hồi…", "Waiting for a reply…"))
                    Button(copy("Dừng", "Stop"), role: .cancel) { cancel() }
                        .accessibilityIdentifier("assistant.stop")
                }
            } footer: {
                privacyNotice
            }
            if let status { Text(status).accessibilityIdentifier("assistant.status") }
            if let lastReply { replySection(lastReply) }
            Section(copy("Gợi ý để bắt đầu", "Try asking")) {
                example("Làm sao để lưu câu trong Luyện nói?", "How do I save a sentence in Speaking?")
                example("Phương pháp luyện nghe nào hiệu quả?", "How can I improve my listening?")
                example("Tạo 8 thành ngữ B1 về công việc", "Create 8 B1 idioms about work")
                example("Dịch từ resilient", "Define resilient")
            }.disabled(pending != nil)
        }
        .navigationTitle(copy("Trợ lý ảo", "Assistant"))
        .navigationBarTitleDisplayMode(.inline)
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
                Button(copy("Mở Cài đặt AI", "Open AI settings"), action: openSettings)
            }
        }
    }

    @ViewBuilder private func replySection(_ reply: Reply) -> some View {
        Section {
            switch reply {
            case .local(let q, let text):
                questionLabel(q)
                Text(copy("Hướng dẫn có sẵn", "Built-in help")).font(.caption).foregroundStyle(.secondary)
                Text(verbatim: text)
            case .draft(let q, let draft):
                questionLabel(q)
                Text(copy("Đã soạn bản nháp, chưa gửi yêu cầu tạo bài.", "Draft prepared. Nothing was sent to generate it."))
                let kind = draft.mode.title(english: english)
                let count = draft.mode == .topic ? copy(" · \(draft.count) mục", " · \(draft.count) items") : ""
                Text(kind + " · " + draft.level.rawValue + count)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("assistant.draft.summary")
                if draft.mode == .topic && !StudioDraft.topicCountRange.contains(draft.count) {
                    Text(copy("Mở bản nháp để đổi số mục thành một số nguyên từ 1 đến 50.",
                              "Open the draft to change the count to a whole number from 1 to 50."))
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("assistant.draft.count.invalid")
                }
                Button(previousReply ? copy("Mở bản nháp trước", "Open previous draft")
                                     : copy("Mở bản nháp", "Open draft")) { openDraft(draft) }
                    .accessibilityIdentifier("assistant.openDraft")
            case .answer(let q, let content, let provider):
                questionLabel(q)
                Text(copy("Phản hồi AI · \(provider.title)", "AI reply · \(provider.title)"))
                    .font(.caption).foregroundStyle(.secondary)
                Text(verbatim: content.text)
                if let ipa = content.ipa {
                    Text(copy("IPA Anh–Mỹ do AI gợi ý: \(ipa)", "AI-suggested US IPA: \(ipa)"))
                        .accessibilityIdentifier("assistant.ipa")
                } else if StudioGuide.expectsIPA(for: q) {
                    Text(copy("Chưa có phiên âm IPA phù hợp trong phản hồi này.",
                              "There is no usable IPA in this reply."))
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text(previousReply ? copy("Phản hồi cho câu hỏi trước", "Reply to your previous question")
                               : copy("Phản hồi", "Reply"))
                .accessibilityIdentifier(previousReply ? "assistant.reply.previous" : "assistant.reply.current")
        }
    }

    private func questionLabel(_ value: String) -> some View {
        Text(verbatim: value).font(.headline)
    }

    private func example(_ vi: String, _ en: String) -> some View {
        Button(copy(vi, en)) { question = copy(vi, en) }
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
                notice(copy("Câu này cần AI. Hãy cấu hình nhà cung cấp, hoặc thử một câu hỏi thao tác bên dưới.",
                            "This question needs AI. Configure a provider, or try one of the usage questions below."))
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
        AccessibilityNotification.Announcement(message).post()
    }

    private func announceReply() {
        AccessibilityNotification.Announcement(copy("Đã có phản hồi.", "Reply ready.")).post()
    }
}
#endif
