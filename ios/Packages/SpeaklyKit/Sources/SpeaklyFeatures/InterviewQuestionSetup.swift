#if os(iOS)
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// Separate from the local profile editor and the per-answer review. Neither
/// opening this section nor previewing it performs a network request.
struct InterviewQuestionSetup<SetupRows: View>: View {
    let english: Bool
    let count: Int
    let client: (any AIClient)?
    let start: @MainActor (Int, Data) throws -> Void
    @ViewBuilder let setupRows: () -> SetupRows

    private struct Revision: Equatable {
        let background: Bool
        let epoch: UInt64
        let english: Bool
    }
    private struct Preview: Identifiable {
        let id = UUID()
        let request: InterviewQuestionRequest
        let recipient: String
        let revision: UInt64
    }

    @Environment(\.scenePhase) private var phase
    @Environment(\.speaklyAISettingsEpoch) private var epoch
    @State private var generator: InterviewQuestionGenerator?
    @State private var typed = InterviewQuestionCriteria()
    @State private var preview: Preview?
    @State private var showingEditor = false
    @FocusState private var editing: String?
    @State private var failure = false
    @State private var work: Task<Void, Never>?
    @State private var ticket = UUID()

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }
    private var request: InterviewQuestionRequest? { .init(count: count, typed: typed) }
    private var offlineNotice: String {
        t("Bộ có sẵn dùng được ngoại tuyến. Tạo bộ riêng cần một dịch vụ AI văn bản đã cấu hình.",
          "The question bank works offline. A custom set needs a configured text AI service.")
    }

    var body: some View {
        SpeaklyForm {
            setupRows()
            questionSetup
        }
        .sheet(isPresented: $showingEditor, onDismiss: cancel) {
            // An interactive swipe does not report dismissal until its
            // animation finishes. During work use Close or Cancel instead;
            // both invalidate the request before changing presentation.
            editor.interactiveDismissDisabled(work != nil)
        }
        .onChange(of: showingEditor) { _, open in
            if !open { cancel() }
        }
        .task(id: Revision(background: phase == .background, epoch: epoch, english: english)) {
            cancel()
            generator = nil
            guard phase != .background, let client else { return }
            let settings = await client.snapshot()
            guard !Task.isCancelled else { return }
            generator = InterviewQuestionGenerator(client: client, settings: settings, english: english)
        }
        .onChange(of: request) { _, current in
            // A keyboard commit of equivalent, trimmed text must not close a
            // newly presented preview. Real edits still revoke its approval.
            if let preview, preview.request == current { return }
            cancel()
        }
        .onChange(of: phase) { _, next in if next == .background { cancel() } }
        .onDisappear { cancel() }
    }

    private var questionSetup: some View {
        Section {
            if generator != nil {
                Button {
                    showingEditor = true
                } label: {
                    Label(t("Tạo bộ câu hỏi từ tiêu chí riêng", "Create questions from your criteria"), systemImage: "sparkles")
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityIdentifier("interview.generate.open")
            } else {
                Text(offlineNotice)
                    .font(.footnote).accessibilityIdentifier("interview.generate.offline")
            }
        } header: { Text(t("Câu hỏi AI", "AI questions")) }
    }

    // Keep editing and one-use disclosure in the same presenter. The primary
    // action stays reachable above the keyboard without a scroll of the Form.
    private var editor: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let preview {
                    disclosure(preview)
                } else {
                    criteria
                }
                Divider()
                editorActions
                    .frame(maxWidth: .infinity)
                    .padding(12)
                    .background(SpeaklyWeb.surface)
            }
            .navigationTitle(preview == nil ? t("Tạo câu hỏi phỏng vấn", "Create interview questions")
                                           : t("Xác nhận trước khi gửi", "Review before sending"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(t("Đóng", "Close")) {
                        editing = nil
                        cancel()
                        showingEditor = false
                    }
                    .accessibilityIdentifier("interview.generate.close")
                }
                if editing != nil {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button(t("Xong", "Done")) { editing = nil }
                            .accessibilityIdentifier("interview.generate.keyboardDone")
                    }
                }
            }
        }
    }

    private var criteria: some View {
        SpeaklyForm {
            Section {
                input(t("Vị trí muốn luyện", "Target role"), $typed.role, 90, "role")
                DisclosureGroup(t("Tiêu chí khác (tùy chọn)", "More criteria (optional)")) {
                    input(t("Kinh nghiệm liên quan", "Relevant experience"), $typed.background, 240, "experience")
                    input(t("Nội dung muốn luyện", "What to practise"), $typed.focus, 800, "focus")
                    input(t("Yêu cầu công việc", "Job requirements"), $typed.description, 1_600, "job")
                }
            } footer: {
                Text(t("Chỉ nhập những gì bạn muốn gửi, không cần tên thật hay tên công ty. Hồ sơ đã lưu không tự điền vào đây.",
                       "Type only what you want to send. No name or employer is needed. Saved profile details are not filled in."))
                    .font(.footnote)
            }
            if generator == nil {
                Text(offlineNotice).font(.footnote)
                    .accessibilityIdentifier("interview.generate.offline")
            } else if failure {
                Text(t("Chưa tạo được bộ câu hỏi hợp lệ. Bạn có thể thử lại hoặc bắt đầu với bộ có sẵn.",
                       "No valid question set was received. Try again or start with the question bank."))
                    .accessibilityIdentifier("interview.generate.error")
            }
        }
    }

    private func disclosure(_ item: Preview) -> some View {
        SpeaklyForm {
            Section(t("Nơi nhận", "Recipient")) {
                Text(verbatim: item.recipient)
                    .accessibilityIdentifier("interview.generate.recipient")
            }
            Section(t("Nội dung sẽ gửi", "What will be sent")) {
                LabeledContent(t("Số câu", "Questions"), value: String(item.request.count))
                let fields = item.request.criteria
                line(t("Vị trí muốn luyện", "Target role"), fields.role, "role")
                line(t("Kinh nghiệm liên quan", "Relevant experience"), fields.background, "experience")
                line(t("Nội dung muốn luyện", "What to practise"), fields.focus, "focus")
                line(t("Yêu cầu công việc", "Job requirements"), fields.description, "job")
                Text(t("Không gửi hồ sơ đã lưu, lịch sử, câu trả lời hay âm thanh. Đồng ý lần này không bật gửi cho lượt sau.",
                       "No saved profile, history, answers or audio. This approval applies only to this request."))
                    .font(.footnote)
            }
        }
    }

    @ViewBuilder private var editorActions: some View {
        if let preview {
            VStack(spacing: 4) {
                Button(t("Gửi và tạo bộ câu hỏi", "Send and create questions")) { send(preview) }
                    .buttonStyle(SpeaklyPrimaryButtonStyle()).controlSize(.large)
                    .accessibilityIdentifier("interview.generate.send")
                Button(t("Quay lại sửa", "Go back and edit")) { self.preview = nil }
                    .buttonStyle(SpeaklyLinkButtonStyle())
                    .accessibilityIdentifier("interview.generate.edit")
            }
        } else if work != nil {
            VStack(spacing: 4) {
                ProgressView(t("Đang tạo bộ câu hỏi…", "Creating questions…"))
                Button(t("Hủy yêu cầu", "Cancel request")) { cancel() }
                    .buttonStyle(SpeaklyLinkButtonStyle())
                    .accessibilityIdentifier("interview.generate.cancel")
            }
        } else {
            Button(t("Xem nội dung sẽ gửi", "Preview what will be sent")) {
                guard phase == .active, let generator, let request else { return }
                editing = nil
                preview = Preview(request: request, recipient: generator.provider, revision: generator.revision)
            }
            .buttonStyle(SpeaklyPrimaryButtonStyle()).controlSize(.large)
            .accessibilityIdentifier("interview.generate.preview")
            .disabled(request == nil || generator == nil)
        }
    }

    private func input(_ label: String, _ value: Binding<String>, _ limit: Int, _ id: String) -> some View {
        TextField(label, text: value, axis: .vertical).lineLimit(1...4).focused($editing, equals: id)
            .accessibilityLabel(label).accessibilityIdentifier("interview.generate." + id)
            .disabled(work != nil)
            .onChange(of: value.wrappedValue) { _, s in
                if s.utf16.count > limit { value.wrappedValue = InterviewProfile.clip(s, limit) }
            }
    }

    @ViewBuilder private func line(_ title: String, _ text: String, _ id: String) -> some View {
        if !text.isEmpty {
            VStack(alignment: .leading) {
                Text(title).font(.caption)
                Text(verbatim: text).textSelection(.enabled)
                    .accessibilityIdentifier("interview.generate.disclosed." + id)
            }
        }
    }

    private func cancel() {
        ticket = UUID()
        work?.cancel(); work = nil; preview = nil
        failure = false
    }

    private func send(_ item: Preview) {
        guard showingEditor, phase == .active, work == nil, preview?.id == item.id,
              request == item.request, let generator,
              generator.provider == item.recipient, generator.revision == item.revision else {
            preview = nil; return
        }
        preview = nil; failure = false
        let key = UUID()
        ticket = key
        work = Task { @MainActor in
            defer { if ticket == key { work = nil } }
            do {
                try Task.checkCancellation()
                let data = try await generator.generate(item.request)
                guard !Task.isCancelled, showingEditor, ticket == key,
                      phase != .background, item.request == request else { return }
                try start(item.request.count, data)
                showingEditor = false
            } catch {
                if !Task.isCancelled, showingEditor, ticket == key { failure = true }
            }
        }
    }
}
#endif
