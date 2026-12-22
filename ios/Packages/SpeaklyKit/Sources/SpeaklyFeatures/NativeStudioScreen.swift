#if os(iOS)
import Accessibility
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI
import UniformTypeIdentifiers

@MainActor
public struct NativeStudioScreen: View {
    private let english: Bool
    private let client: (any AIClient)?
    private let shelf: any StudioShelf
    private let media: (any MediaPracticeService)?
    private let openSettings: @MainActor () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.speaklyAISettingsEpoch) private var aiEpoch
    @State private var draft: StudioDraft
    @State private var countText: String
    /// The topic that is not the learner's unsent typing: prefilled, or already turned into an exercise.
    @State private var settledTopic: String
    @State private var ai = AIState()
    @State private var preview: StudioExercise?
    @State private var previous = false
    @State private var belongsToShelf = false
    @State private var entries: [StudioSavedExercise] = []
    @State private var operation: Task<Void, Never>?
    @State private var working: Operation?
    @State private var progress = 0
    @State private var status: String?
    @State private var importer = false
    @State private var pendingRemoval: StudioSavedExercise?

    private enum Operation: Equatable { case generating, importing, saving, removing }

    public init(english: Bool, client: (any AIClient)?, shelf: any StudioShelf,
                draft: StudioDraft? = nil, media: (any MediaPracticeService)? = nil,
                openSettings: @escaping @MainActor () -> Void) {
        self.english = english
        self.client = client
        self.shelf = shelf
        self.media = media
        self.openSettings = openSettings
        let initialDraft = draft ?? StudioDraft()
        self._draft = State(initialValue: initialDraft)
        self._countText = State(initialValue: String(initialDraft.count))
        self._settledTopic = State(initialValue: initialDraft.topic)
    }

    private var topicCount: Int? { StudioDraft.topicCount(from: countText) }

    private var topicTyped: Bool {
        draft.topic != settledTopic && !draft.topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func copy(_ vi: String, _ en: String) -> String { english ? en : vi }

    public var body: some View {
        SpeaklyForm {
            draftFields
            if let status { Text(status).accessibilityIdentifier("studio.status") }
            if let preview {
                Section {
                    NavigationLink {
                        StudioExerciseScreen(exercise: preview, english: english, media: media)
                    } label: {
                        VStack(alignment: .leading) {
                            Text(verbatim: english ? preview.title.english : preview.title.vietnamese)
                                .font(.headline)
                            Text("\(preview.level.rawValue) · \(preview.mode.title(english: english))")
                                .foregroundStyle(SpeaklyWeb.muted)
                        }
                    }.accessibilityIdentifier("studio.preview")
                    if !belongsToShelf {
                        Button(copy("Lưu bài trên iPhone", "Save on this iPhone")) { save(preview) }
                            .disabled(working != nil)
                            .accessibilityIdentifier("studio.save")
                    }
                } header: {
                    Text(previous ? copy("Bài của lượt trước", "Previous exercise")
                                  : copy("Bài sẵn sàng để luyện", "Ready to practise"))
                        .accessibilityIdentifier(previous ? "studio.previous" : "studio.ready")
                } footer: {
                    if previous {
                        Text(copy("Đây không phải kết quả của yêu cầu mới. Bạn vẫn có thể mở hoặc lưu bài cũ.",
                                  "This is not the result of your latest request. You can still open or save the earlier one."))
                    } else {
                        Text(copy("Kiểm tra nội dung do AI tạo trước khi luyện. Chỉ lưu khi bạn bấm nút lưu.",
                                  "Check AI-generated content before practice. It is saved only when you choose Save."))
                    }
                }
            }
            savedSection
        }
        .navigationTitle(copy("Tạo bài luyện với AI", "Create an AI exercise"))
        // An unsaved exercise or typed topic survives opening a preview, but not closing the sheet.
        .guardsExit(when: (preview != nil && !belongsToShelf) || topicTyped, whileCovered: true)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: aiEpoch) {
            if let client { ai = await client.snapshot() }
        }
        .task {
            do { entries = try await shelf.saved() }
            catch { notice(copy("Không đọc được kho bài đã lưu.", "Could not open saved exercises.")) }
        }
        .onChange(of: draft) { _, _ in if preview != nil { previous = true } }
        .onChange(of: countText) { _, _ in
            if draft.mode == .topic, preview != nil { previous = true }
        }
        .onDisappear {
            if working == .generating || working == .importing { cancel(announce: false) }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background && working == .generating { cancel(announce: false) }
        }
        .fileImporter(isPresented: $importer, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            switch result {
            case .success(let urls):
                guard urls.count == 1, let url = urls.first else { return }
                prepareFile(url)
            case .failure:
                notice(copy("Không mở được tệp JSON.", "Could not open the JSON file."))
            }
        } onCancellation: {
            notice(copy("Đã hủy chọn tệp. Không có dữ liệu thay đổi.", "File selection canceled. Nothing was changed."))
        }
        .alert(copy("Xóa bài đã lưu?", "Delete the saved exercise?"), isPresented: Binding(
            get: { pendingRemoval != nil }, set: { if !$0 { pendingRemoval = nil } }
        ), presenting: pendingRemoval) { entry in
            Button(copy("Hủy", "Cancel"), role: .cancel) {}
            Button(copy("Xóa", "Delete"), role: .destructive) { remove(entry) }
        } message: { entry in
            Text(verbatim: english ? entry.exercise.title.english : entry.exercise.title.vietnamese)
        }
    }

    private var draftFields: some View {
        Section {
            Group {
                Picker(copy("Dạng bài", "Exercise type"), selection: $draft.mode) {
                    ForEach(StudioMode.allCases, id: \.self) { mode in
                        Text(mode.title(english: english)).tag(mode)
                    }
                }.accessibilityIdentifier("studio.type")
                Picker(copy("Trình độ CEFR", "CEFR level"), selection: $draft.level) {
                    ForEach(StudioLevel.allCases, id: \.self) { level in
                        Text(level.rawValue).tag(level)
                    }
                }.accessibilityIdentifier("studio.level")
                if draft.mode == .topic {
                    TextField(copy("Số mục (1–50)", "Items (1–50)"), text: $countText)
                        .keyboardType(.numberPad)
                        .accessibilityIdentifier("studio.count")
                    if topicCount == nil {
                        Text(StudioIssue.badCount.message(english: english))
                            .foregroundStyle(SpeaklyWeb.muted)
                            .accessibilityIdentifier("studio.count.invalid")
                    }
                    Text(copy("Mỗi mục có một câu ví dụ. Danh sách dài được tạo theo nhóm tối đa 10 mục.",
                              "Each item gets one example sentence; longer lists are generated in groups of up to 10."))
                        .foregroundStyle(SpeaklyWeb.muted)
                }
                TextField(copy("Chủ đề bạn muốn luyện", "Topic to practise"), text: $draft.topic, axis: .vertical)
                    .lineLimit(2...5)
                    .accessibilityIdentifier("studio.topic")
                if draft.topic.utf16.count > 500 {
                    Text(StudioIssue.badTopic.message(english: english)).foregroundStyle(SpeaklyWeb.muted)
                }
            }.disabled(working != nil)

            if ai.textReady, client != nil {
                Text(copy(
                    "Khi bấm Tạo bài, chỉ yêu cầu văn bản được gửi đến \(ai.textDestination). Hãy bỏ thông tin riêng tư.",
                    "Generate sends only the text request to \(ai.textDestination). Leave out private details."
                )).foregroundStyle(SpeaklyWeb.muted)
                if !ai.useManagedText, ai.destination == "openrouter.ai" { OpenRouterDisclosure(english: english) }
                if !ai.useManagedText, ai.textFallback {
                    Text(copy("Nếu cần, cùng yêu cầu văn bản có thể được gửi tới Groq theo cài đặt của bạn.",
                              "The same text may also go to Groq if needed, as allowed in your settings."))
                        .foregroundStyle(SpeaklyWeb.muted)
                }
                if entries.count >= StudioShelfLimit.exercises {
                    // Say it before a request is spent on an exercise that cannot be saved.
                    Text(copy("Kho bài của tôi đã đầy (\(entries.count)/\(StudioShelfLimit.exercises)). Xóa một bài cũ trước khi lưu bài mới.",
                              "My exercises is full (\(entries.count)/\(StudioShelfLimit.exercises)). Delete an older one before saving a new one."))
                        .foregroundStyle(SpeaklyWeb.accentDark)
                        .accessibilityIdentifier("studio.shelfFull")
                }
                Button(copy("Tạo bài", "Generate")) { generate() }
                    .disabled(working != nil || draft.topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                              || draft.topic.utf16.count > 500
                              || (draft.mode == .topic && topicCount == nil))
                    .accessibilityIdentifier("studio.generate")
            } else {
                Text(copy("Chưa cấu hình AI để tạo bài mới. Bạn vẫn có thể mở bài đã lưu và tệp hợp lệ.",
                          "An AI provider is not ready. You can still open saved exercises and valid files."))
                    .foregroundStyle(SpeaklyWeb.muted)
                if client != nil {
                    Button(copy("Mở Cài đặt AI", "Open AI settings"), action: openSettings)
                }
            }

            if let working {
                if working == .generating, draft.mode == .topic, let goal = topicCount {
                    ProgressView(value: Double(progress), total: Double(goal)) {
                        Text(copy("Đã tạo \(progress)/\(goal) mục", "Generated \(progress)/\(goal) items"))
                    }
                } else {
                    ProgressView(workLabel(working))
                }
                if working == .generating || working == .importing {
                    Button(copy("Hủy", "Cancel"), role: .cancel) { cancel() }
                        .accessibilityIdentifier("studio.cancel")
                }
            }
        } header: {
            Text(copy("Yêu cầu bài luyện", "Exercise request"))
        }
    }

    private var savedSection: some View {
        Section {
            Button(copy("Mở tệp bài luyện JSON", "Open an exercise JSON file")) { importer = true }
                .disabled(working != nil)
                .accessibilityIdentifier("studio.import")
            if entries.isEmpty { Text(copy("Chưa có bài đã lưu.", "No saved exercises yet.")) }
            ForEach(entries) { entry in
                NavigationLink {
                    StudioExerciseScreen(exercise: entry.exercise, english: english, media: media)
                } label: {
                    VStack(alignment: .leading) {
                        Text(verbatim: english ? entry.exercise.title.english : entry.exercise.title.vietnamese)
                        Text(entry.exercise.level.rawValue).foregroundStyle(SpeaklyWeb.muted)
                    }
                }
                .accessibilityIdentifier("studio.savedEntry")
                .swipeActions {
                    Button(copy("Xóa", "Delete"), role: .destructive) { pendingRemoval = entry }
                        .disabled(working != nil)
                }
                .contextMenu {
                    Button(copy("Xóa bài đã lưu", "Delete saved exercise"), role: .destructive) {
                        pendingRemoval = entry
                    }.disabled(working != nil)
                }
            }
        } header: {
            Text(copy("Bài của tôi", "My exercises"))
        }
    }

    private func generate() {
        guard working == nil, let client, ai.textReady else { return }
        previous = preview != nil
        var edited = draft
        if edited.mode == .topic {
            guard let topicCount else { showError(StudioIssue.badCount); return }
            edited.count = topicCount
        }
        let request: StudioDraft
        do { request = try edited.validated() }
        catch { showError(error); return }
        let revision = ai.revision
        let sentTopic = draft.topic
        working = .generating
        status = nil
        progress = 0
        operation = Task { @MainActor in
            do {
                let next = try await StudioEngine.generate(request, send: { prompt in
                    try await client.generate(system: prompt.system, user: prompt.user, revision: revision).text
                }) { done, _ in
                    guard !Task.isCancelled else { return }
                    await MainActor.run {
                        if !Task.isCancelled && working == .generating { progress = done }
                    }
                }
                guard !Task.isCancelled else { return }
                preview = next
                previous = false
                belongsToShelf = false
                settledTopic = sentTopic
                notice(copy("Bài đã sẵn sàng để xem.", "Exercise is ready to preview."))
            } catch {
                if !Task.isCancelled { showError(error) }
            }
            if !Task.isCancelled {
                let latest = await client.snapshot()
                guard !Task.isCancelled else { return }
                ai = latest
                finish()
            }
        }
    }

    private func prepareFile(_ url: URL) {
        guard working == nil else { return }
        previous = preview != nil
        working = .importing
        status = nil
        operation = Task { @MainActor in
            do {
                let next = try await shelf.prepareFile(at: url)
                guard !Task.isCancelled else { return }
                preview = next
                previous = false
                belongsToShelf = false
                notice(copy("Tệp hợp lệ. Hãy xem trước rồi chọn lưu nếu cần.",
                            "Valid exercise file. Preview it, then choose whether to save."))
            } catch { if !Task.isCancelled { showError(error) } }
            if !Task.isCancelled { finish() }
        }
    }

    private func save(_ exercise: StudioExercise) {
        guard working == nil, exercise == preview else { return }
        working = .saving
        status = nil
        operation = Task { @MainActor in
            do {
                let entry = try await shelf.save(exercise)
                if !entries.contains(where: { $0.id == entry.id }) { entries.insert(entry, at: 0) }
                belongsToShelf = true
                notice(copy("Đã lưu bài trên iPhone.", "Exercise saved on this iPhone."))
            } catch { showError(error) }
            finish()
        }
    }

    private func remove(_ entry: StudioSavedExercise) {
        guard working == nil else { return }
        working = .removing
        operation = Task { @MainActor in
            do {
                try await shelf.remove(id: entry.id)
                entries.removeAll { $0.id == entry.id }
                if preview == entry.exercise { belongsToShelf = false }
                notice(copy("Đã xóa bài khỏi kho cá nhân.", "Exercise removed from your shelf."))
            } catch { showError(error) }
            finish()
        }
    }

    private func finish() {
        working = nil
        operation = nil
    }

    private func cancel(announce: Bool = true) {
        operation?.cancel()
        finish()
        if announce { notice(copy("Đã dừng. Không tự lưu bài.", "Stopped. No exercise was saved.")) }
    }

    private func notice(_ value: String) {
        status = value
        AccessibilityNotification.Announcement(value).post()
    }

    private func showError(_ error: any Error) {
        if let known = error as? StudioIssue { notice(known.message(english: english)) }
        else if let known = error as? AIFailure { notice(known.message(english: english)) }
        else { notice(copy("Chưa hoàn thành thao tác. Hãy thử lại.", "The action did not finish. Try again.")) }
    }

    private func workLabel(_ kind: Operation) -> String {
        switch kind {
        case .generating: copy("Đang tạo và kiểm tra bài…", "Generating and validating…")
        case .importing: copy("Đang kiểm tra tệp…", "Checking the file…")
        case .saving: copy("Đang lưu…", "Saving…")
        case .removing: copy("Đang xóa…", "Removing…")
        }
    }
}
#endif
