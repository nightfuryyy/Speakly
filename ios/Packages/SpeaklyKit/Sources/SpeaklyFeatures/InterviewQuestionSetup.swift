#if os(iOS)
import Foundation
import SpeaklyCore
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
        let scene: ScenePhase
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
    @State private var expanded = false
    @FocusState private var editing: String?
    @State private var failure = false
    @State private var work: Task<Void, Never>?
    @State private var ticket = UUID()

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }
    private var request: InterviewQuestionRequest? { .init(count: count, typed: typed) }

    var body: some View {
        // Keep the presenter mounted when the keyboard or scroll position
        // changes. A Section or button inside Form can be recycled precisely
        // when its Preview action dismisses the keyboard.
        Form {
            setupRows()
            questionSetup
        }
        .toolbar {
            if editing != nil {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(t("Xong", "Done")) { editing = nil }
                        .accessibilityIdentifier("interview.generate.keyboardDone")
                }
            }
        }
        .sheet(item: $preview) { item in
            previewForm(item)
        }
        .task(id: Revision(scene: phase, epoch: epoch, english: english)) {
            cancel()
            generator = nil
            guard phase == .active, let client else { return }
            let settings = await client.snapshot()
            guard !Task.isCancelled, phase == .active else { return }
            generator = InterviewQuestionGenerator(client: client, settings: settings, english: english)
        }
        .onChange(of: request) { _, current in
            // A keyboard commit of equivalent, trimmed text must not close a
            // newly presented preview. Real edits still revoke its approval.
            if let preview, preview.request == current { return }
            cancel()
        }
        .onChange(of: phase) { _, next in if next != .active { cancel() } }
        .onDisappear { cancel() }
    }

    private var questionSetup: some View {
        Section {
            if let generator {
                Button {
                    expanded.toggle()
                    if !expanded { editing = nil }
                } label: {
                    HStack {
                        Text(t("Tạo bộ câu hỏi từ tiêu chí riêng", "Create questions from your criteria"))
                        Spacer()
                        Image(systemName: expanded ? "chevron.up" : "chevron.down").accessibilityHidden(true)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }
                .accessibilityIdentifier("interview.generate.open")
                .accessibilityValue(expanded ? t("Đã mở", "Expanded") : t("Đã thu", "Collapsed"))
                .disabled(work != nil)
                if expanded {
                    Text(t("Chỉ nhập những gì bạn muốn gửi, không cần tên thật hay tên công ty. Hồ sơ đã lưu không tự điền vào đây.",
                           "Type only what you want to send. No name or employer is needed. Saved profile details are not filled in."))
                        .font(.footnote)
                    input(t("Vị trí muốn luyện", "Target role"), $typed.role, 90, "role")
                    input(t("Kinh nghiệm liên quan", "Relevant experience"), $typed.background, 240, "experience")
                    input(t("Nội dung muốn luyện", "What to practise"), $typed.focus, 800, "focus")
                    input(t("Yêu cầu công việc", "Job requirements"), $typed.description, 1_600, "job")
                    if work == nil {
                        Button(t("Xem nội dung sẽ gửi", "Preview what will be sent")) {
                            guard phase == .active, let request else { return }
                            editing = nil
                            preview = Preview(request: request, recipient: generator.provider, revision: generator.revision)
                        }
                        .accessibilityIdentifier("interview.generate.preview").disabled(request == nil)
                    } else {
                        ProgressView(t("Đang tạo bộ câu hỏi…", "Creating questions…"))
                        Button(t("Hủy yêu cầu", "Cancel request")) { cancel() }
                            .accessibilityIdentifier("interview.generate.cancel")
                    }
                    if failure {
                        Text(t("Chưa tạo được bộ câu hỏi hợp lệ. Bạn có thể thử lại hoặc bắt đầu với bộ có sẵn.",
                               "No valid question set was received. Try again or start with the question bank."))
                            .accessibilityIdentifier("interview.generate.error")
                    }
                }
            } else {
                Text(t("Bộ có sẵn dùng được ngoại tuyến. Tạo bộ riêng cần một dịch vụ AI văn bản đã cấu hình.",
                       "The question bank works offline. A custom set needs a configured text AI service."))
                    .font(.footnote).accessibilityIdentifier("interview.generate.offline")
            }
        } header: { Text(t("Câu hỏi AI", "AI questions")) }
    }

    private func previewForm(_ item: Preview) -> some View {
        NavigationStack {
            Form {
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
                Button(t("Gửi và tạo bộ câu hỏi", "Send and create questions")) { send(item) }
                    .accessibilityIdentifier("interview.generate.send")
                Button(t("Quay lại sửa", "Go back and edit"), role: .cancel) { preview = nil }
                    .accessibilityIdentifier("interview.generate.edit")
            }
            .navigationTitle(t("Xác nhận trước khi gửi", "Review before sending"))
            .navigationBarTitleDisplayMode(.inline)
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
        guard phase == .active, work == nil, preview?.id == item.id,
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
                guard !Task.isCancelled, ticket == key, phase == .active,
                      item.request == request else { return }
                try start(item.request.count, data)
            } catch {
                if !Task.isCancelled && ticket == key { failure = true }
            }
        }
    }
}
#endif
