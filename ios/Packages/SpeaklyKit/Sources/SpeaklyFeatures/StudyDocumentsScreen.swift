#if os(iOS)
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI
import UniformTypeIdentifiers

#if DEBUG && targetEnvironment(simulator)
private nonisolated struct StudySimulatedPickerKey: EnvironmentKey {
    static let defaultValue: URL? = nil
}

public extension EnvironmentValues {
    var studySimulatedPickerURL: URL? {
        get { self[StudySimulatedPickerKey.self] }
        set { self[StudySimulatedPickerKey.self] = newValue }
    }
}
#endif

private struct StudyLaunch: Identifiable {
    let id = UUID()
    let items: [StudyLesson]
    let initial: Int
}

private enum StudyOperation: Equatable {
    case preview, save, delete, retry
}

private struct StudyAction {
    let id: UUID
    let operation: StudyOperation
    let task: Task<Void, Never>
}

private nonisolated struct StudyQuery: Equatable, Sendable {
    let pack: UUID
    let filters: StudyFilters
    let done: Set<String>
}

private struct StudyMatches {
    let query: StudyQuery
    let rows: [StudyLesson]
}

public struct StudyDocumentsScreen: View {
    private let english: Bool
    private let store: any StudyDocumentStore
    private let siteLibrary: (@MainActor () -> AnyView)?
    @State private var showLibrary = false
    private let makeAudio: @MainActor (LearningCard, Data?) -> any PracticeAudio
    @State private var saved: StudyDocumentSnapshot?
    @State private var memory: StudyPack?
    @State private var temporaryDone = Set<String>()
    @State private var filters = StudyFilters()
    @State private var searchPresented = false
    @State private var picker = false
    @State private var preview: StudyPack?
    @State private var launch: StudyLaunch?
    @Environment(\.scenePhase) private var scenePhase
    #if DEBUG && targetEnvironment(simulator)
    @Environment(\.studySimulatedPickerURL) private var simulatedPicker
    #endif
    @State private var action: StudyAction?
    @State private var matches: StudyMatches?
    @State private var cleanupPending = false
    @State private var confirmRemoval = false
    @State private var confirmIsolation = false
    @State private var damagedIndex: StudyIndexDamage?
    @State private var proposedIsolation: StudyIndexDamage?
    @State private var isolated = false
    @State private var loaded = false
    @State private var readOnly = false
    @State private var issue: String?

    public init(english: Bool, store: any StudyDocumentStore,
                siteLibrary: (@MainActor () -> AnyView)? = nil,
                makeAudio: @escaping @MainActor (LearningCard, Data?) -> any PracticeAudio) {
        self.english = english
        self.store = store
        self.siteLibrary = siteLibrary
        self.makeAudio = makeAudio
    }

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }
    private var active: StudyPack? { memory ?? saved?.pack }
    private var done: Set<String> { memory != nil ? temporaryDone : (saved?.done ?? []) }
    private var writeInProgress: Bool { action != nil && action?.operation != .preview }
    private var query: StudyQuery? {
        active.map { StudyQuery(pack: $0.id, filters: filters, done: filters.unfinished ? done : []) }
    }

    public var body: some View {
        let selectedQuery = query
        return SpeaklyList {
            Section {
                if siteLibrary != nil {
                    Button { showLibrary = true } label: {
                        Label(t("Kho riêng Speakly", "Speakly private library"), systemImage: "lock.icloud")
                            .frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("documents.site")
                    .disabled(action != nil)
                }
                if writeInProgress || !loaded {
                    ProgressView()
                }
                if let issue {
                    Label(issue, systemImage: "exclamationmark.triangle")
                        .font(.callout).accessibilityIdentifier("documents.error")
                }
                if cleanupPending {
                    Label(t("Còn bản sao cũ chưa dọn được trên thiết bị.",
                            "An old device copy still needs cleanup."),
                          systemImage: "exclamationmark.triangle")
                        .font(.callout).accessibilityIdentifier("documents.cleanupPending")
                }
                if readOnly || cleanupPending {
                    Button(t("Thử đọc lại bản lưu", "Retry device copy")) {
                        start(.retry) { _ in await loadSaved() }
                    }
                    .frame(minHeight: 44).disabled(action != nil)
                    .accessibilityIdentifier("documents.retry")
                }
                if let damagedIndex {
                    Button(t("Tách chỉ mục bị hỏng…", "Set damaged index aside…")) {
                        proposedIsolation = damagedIndex
                        confirmIsolation = true
                    }
                    .frame(minHeight: 44).disabled(action != nil)
                    .accessibilityIdentifier("documents.isolateIndex")
                }
                if isolated {
                    Label(t("Đã tách chỉ mục. Bạn có thể nhập và lưu gói mới.",
                            "Index set aside. You can import and save a new pack."),
                          systemImage: "checkmark.circle")
                        .font(.callout).accessibilityIdentifier("documents.isolated")
                }
            } footer: {
                Text(t("Gói speakly-study-1 · 1–100 bài · tối đa 16 MB. Không tự mở liên kết hay gửi tài liệu cho AI.",
                       "speakly-study-1 · 1–100 lessons · up to 16 MB. Links are never fetched; no AI upload."))
            }
            if let pack = active {
                summary(pack).disabled(writeInProgress)
                filtersAndLessons(pack, request: selectedQuery).disabled(writeInProgress)
            } else if loaded {
                ContentUnavailableView(t("Chưa có tài liệu", "No documents yet"),
                                       systemImage: "doc.text",
                                       description: Text(t("Chọn gói JSON trong Tệp. Xem trước rồi dùng tạm hoặc lưu trên máy, không cần tài khoản.",
                                                           "Choose a JSON lesson pack in Files. Preview it, then use it temporarily or save on this device. No account required.")))
                    .accessibilityIdentifier("documents.empty")
            }
        }
        .navigationTitle(t("Tài liệu của tôi", "My documents"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if action?.operation == .preview {
                    Button(role: .cancel, action: cancelPreview) {
                        Text(t("Hủy nhập", "Cancel import")).frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("documents.cancelImport")
                } else {
                    Button(action: openPicker) {
                        Label(t("Nhập JSON", "Import JSON"), systemImage: "square.and.arrow.down")
                            .labelStyle(.titleAndIcon)
                            .frame(minHeight: 44)
                    }
                    .accessibilityLabel(t("Nhập bài học từ tệp JSON", "Import lessons from JSON"))
                    .accessibilityIdentifier("documents.import")
                    .disabled(action != nil || !loaded)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if action?.operation == .preview {
                ProgressView(t("Đang mở tệp đã chọn…", "Opening the selected file…"))
                    .padding(10).frame(maxWidth: .infinity)
                    .background(SpeaklyWeb.surface)
                    .accessibilityIdentifier("documents.importing")
            }
        }
        .searchable(text: Binding(get: { filters.query },
                                  set: { filters.query = StudyFilters.limitedQuery($0) }),
                    isPresented: $searchPresented, prompt: Text(verbatim: t("Tìm bài hoặc cụm từ", "Find a lesson or phrase")))
        .task(id: selectedQuery) {
            guard let selectedQuery, let pack = active, pack.id == selectedQuery.pack else { return }
            let delay: Duration = selectedQuery.filters.query.isEmpty ? .zero : .milliseconds(180)
            do {
                let rows = try await pack.search(selectedQuery.filters, done: selectedQuery.done, debounce: delay)
                guard !Task.isCancelled, query == selectedQuery else { return }
                matches = StudyMatches(query: selectedQuery, rows: rows)
            } catch { /* A replaced query must never update the list. */ }
        }
        .task {
            guard !loaded else { return }
            await loadSaved()
        }
        .fileImporter(isPresented: $picker, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let file): prepare(file)
            case .failure(let error):
                if (error as? CocoaError)?.code != .userCancelled {
                    issue = t("Không mở được tệp đã chọn.", "Could not open that file.")
                }
            }
        }
        .sheet(isPresented: $showLibrary) { siteLibrary?() }
        .sheet(item: $preview) { pack in
            StudyPreview(pack: pack, english: english, replacing: saved != nil, readOnly: readOnly) { persist in
                use(pack, retain: persist)
            }
        }
        .sheet(item: $launch) { request in
            StudyDocumentPractice(items: request.items, initial: request.initial, english: english,
                                  makeAudio: makeAudio, complete: mark)
        }
        .confirmationDialog(t("Xóa gói trên máy và tiến độ của gói?", "Delete this device copy and its progress?"),
                            isPresented: $confirmRemoval) {
            Button(t("Xóa bản lưu", "Delete saved copy"), role: .destructive) { remove() }
        } message: {
            Text(t("Tệp gốc trong Tệp không bị xóa.", "The original file in Files will remain untouched."))
        }
        .alert(t("Tách chỉ mục hỏng và dùng kho mới?", "Set aside the damaged index and start a fresh library?"),
               isPresented: $confirmIsolation) {
            Button(t("Hủy", "Cancel"), role: .cancel) { proposedIsolation = nil }
            Button(t("Tách chỉ mục", "Set index aside"), role: .destructive) { isolate() }
        } message: {
            Text(t("Bài và tiến độ cũ sẽ không còn trong danh sách. Bản sao cũ và tệp gốc không bị xóa.",
                   "Old lessons and progress will no longer appear. The old device copy and original file will not be deleted."))
        }
        .onDisappear { cancelPreview() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                cancelPreview()
                preview = nil
                proposedIsolation = nil
                confirmIsolation = false
            }
        }
    }

    private func summary(_ pack: StudyPack) -> some View {
        Section {
            Label(memory == nil ? t("Đã lưu trên thiết bị", "Saved on this device")
                                : t("Chỉ dùng trong phiên này", "This session only"),
                  systemImage: memory == nil ? "checkmark.circle" : "clock")
            Text(t("Hoàn tất \(done.count)/\(pack.lessons.count) bài · \(pack.audioCount) MP3",
                   "Completed \(done.count)/\(pack.lessons.count) lessons · \(pack.audioCount) MP3"))
                .accessibilityIdentifier("documents.packProgress")
            if memory != nil {
                Button(t("Đóng gói tạm", "Close temporary pack")) {
                    cancelPreview()
                    matches = nil
                    memory = nil
                    temporaryDone = []
                    resetFilters()
                }
                .accessibilityIdentifier("documents.closeTemporary")
            } else {
                Button(t("Xóa bản lưu trên máy", "Delete device copy"), role: .destructive) {
                    cancelPreview()
                    confirmRemoval = true
                }
                .disabled(readOnly)
            }
        }
    }

    @ViewBuilder private func filtersAndLessons(_ pack: StudyPack, request: StudyQuery?) -> some View {
        let current = matches.flatMap { $0.query.pack == pack.id ? $0 : nil }
        let fresh = current?.query == request && current != nil
        let rows = current?.rows ?? []
        Section {
            Picker(t("Nhóm", "Category"), selection: $filters.category) {
                Text(t("Tất cả", "All")).tag("")
                ForEach(pack.categories, id: \.self) { Text($0).tag($0) }
            }
            .accessibilityIdentifier("documents.category")
            Picker(t("Nội dung", "Format"), selection: $filters.type) {
                Text(t("Tất cả", "All")).tag(StudyFormat.all)
                Text("MP3").tag(StudyFormat.audio)
                Text(t("Văn bản", "Text")).tag(StudyFormat.text)
            }
            .accessibilityIdentifier("documents.format")
            Picker(t("Trình độ", "Level"), selection: $filters.level) {
                Text(t("Tất cả", "All")).tag("")
                ForEach(["A1", "A2", "B1", "B2"], id: \.self) { Text($0).tag($0) }
            }
            .accessibilityIdentifier("documents.level")
            LabeledSwitchRow(title: t("Chưa hoàn tất", "Unfinished only"), identifier: "documents.unfinished",
                             isOn: $filters.unfinished)
        }
        Section(fresh ? t("Bài phù hợp", "Matches") + " · \(rows.count)" : t("Tìm bài", "Find lessons")) {
            if !fresh {
                ProgressView(t("Đang lọc bài…", "Finding lessons…"))
                    .accessibilityIdentifier("documents.searching")
            }
            if rows.isEmpty && fresh {
                Button(t("Bỏ bộ lọc", "Clear filters")) { resetFilters() }
                    .accessibilityIdentifier("documents.clearFilters")
            } else if !rows.isEmpty {
                Button {
                    let pending = rows.indices.filter { !done.contains(rows[$0].id) }
                    let first = pending.randomElement() ?? rows.indices.randomElement() ?? 0
                    open(rows, at: first)
                } label: {
                    Label(t("Chọn ngẫu nhiên", "Choose at random"), systemImage: "shuffle").frame(minHeight: 44)
                }
                .disabled(!fresh)
                .accessibilityIdentifier("documents.random")
                ForEach(rows) { row in
                    Button {
                        if let index = rows.firstIndex(where: { $0.id == row.id }) {
                            open(rows, at: index)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(row.title).font(.headline)
                            Text([row.level, row.category, row.mp3 == nil ? nil : "MP3"]
                                .compactMap { $0 }.joined(separator: " · "))
                                .font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
                            if done.contains(row.id) {
                                Label(t("Đã hoàn thành", "Completed"), systemImage: "checkmark.circle")
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .accessibilityIdentifier("documents.lesson." + row.id)
                    .disabled(!fresh)
                }
            }
        }
    }

    private func loadSaved() async {
        do {
            let restored = try await store.saved()
            try Task.checkCancellation()
            if memory == nil, saved?.pack.id != restored?.pack.id {
                matches = nil
                resetFilters()
            }
            saved = restored
            damagedIndex = nil
            readOnly = false
            cleanupPending = restored?.cleanupPending == true
            issue = nil
        } catch StudyDocumentIssue.damagedIndex(let damage) {
            guard !Task.isCancelled else { return }
            markDamaged(damage)
        } catch StudyDocumentIssue.cleanupPending {
            guard !Task.isCancelled else { return }
            saved = nil
            damagedIndex = nil
            readOnly = false
            cleanupPending = true
            issue = nil
        } catch {
            guard !Task.isCancelled, !(error is CancellationError) else { return }
            damagedIndex = nil
            readOnly = true
            issue = t("Chưa đọc được bản lưu. Hãy mở khóa máy rồi thử lại. Bạn vẫn có thể dùng tệp riêng cho phiên này.",
                      "Could not read the device copy. Unlock the device and retry. You can still use a separate file this session.")
        }
        loaded = true
    }

    private func markDamaged(_ damage: StudyIndexDamage) {
        damagedIndex = damage
        isolated = false
        readOnly = true
        cleanupPending = false
        issue = t("Đã phát hiện chỉ mục hỏng. Chưa thay đổi bản lưu cũ.",
                  "The index is damaged. The old device copy has not been changed.")
    }

    private func isolate() {
        defer { proposedIsolation = nil }
        guard let damage = proposedIsolation, damage == damagedIndex, action == nil else { return }
        start(.retry) { _ in
            do {
                try await store.isolate(expected: damage)
                damagedIndex = nil
                isolated = true
                await loadSaved()
            } catch {
                // A stale proof or unavailable volume is not authorization
                // to remove any other file. Require a fresh read/confirmation.
                damagedIndex = nil
                readOnly = true
                issue = t("Chưa tách được chỉ mục. Thử đọc lại trước khi xác nhận.",
                          "Could not set aside that index. Retry the read before confirming again.")
            }
        }
    }

    private func resetFilters() {
        // Clearing a search is explicit. Do not leave the search keyboard
        // over the level picker, matching lessons or practice controls.
        searchPresented = false
        if filters != StudyFilters() { filters = StudyFilters() }
    }

    private func open(_ rows: [StudyLesson], at index: Int) {
        cancelPreview()
        launch = StudyLaunch(items: rows, initial: index)
    }

    private func cancelPreview() {
        guard let running = action, running.operation == .preview else { return }
        action = nil
        running.task.cancel()
    }

    private func start(_ operation: StudyOperation, run: @escaping @MainActor (UUID) async -> Void) {
        guard action == nil else { return }
        let id = UUID()
        action = StudyAction(id: id, operation: operation, task: Task {
            defer { if action?.id == id { action = nil } }
            await run(id)
        })
    }

    private func openPicker() {
        #if DEBUG && targetEnvironment(simulator)
        if let simulatedPicker { prepare(simulatedPicker); return }
        #endif
        picker = true
    }

    private func prepare(_ file: URL) {
        guard action == nil, scenePhase != .background else { return }
        issue = nil
        start(.preview) { id in
            do {
                let pack = try await store.preview(file: file)
                guard action?.id == id, !Task.isCancelled, scenePhase != .background else { return }
                preview = pack
            } catch {
                guard action?.id == id, !Task.isCancelled, !(error is CancellationError) else { return }
                switch error as? StudyDocumentIssue {
                case .busy:
                    issue = t("Lượt đọc trước chưa dừng hẳn. Hãy thử lại sau một lát.",
                              "The previous file read is still stopping. Try again in a moment.")
                case .timedOut:
                    issue = t("Đã dừng chờ tệp. Thử lại hoặc tải tệp về thiết bị trước.",
                              "Stopped waiting for the file. Try again, or download it to your device first.")
                default:
                    issue = t("Không nhập được. Kiểm tra định dạng, dung lượng, liên kết nguồn và MP3 trong tệp.",
                              "Import failed. Check the format, size, approved source links and embedded MP3s.")
                }
            }
        }
    }

    private func use(_ pack: StudyPack, retain: Bool) {
        preview = nil
        if !retain {
            matches = nil
            memory = pack
            temporaryDone = []
            resetFilters()
            return
        }
        guard !readOnly, action == nil else { return }
        start(.save) { _ in
            do {
                let retained = try await store.retain(pack, expected: saved?.revision)
                matches = nil
                saved = retained
                cleanupPending = retained.cleanupPending
                memory = nil
                temporaryDone = []
                resetFilters()
                issue = nil
            } catch StudyDocumentIssue.damagedIndex(let damage) {
                markDamaged(damage)
            } catch StudyDocumentIssue.cleanupPending {
                cleanupPending = true
                // Previous confirmed pack remains active; this is not a successful replacement.
                issue = t("Chưa lưu gói mới.", "The new pack was not saved.")
            } catch {
                issue = t("Chưa lưu được. Hãy mở lại Tài liệu của tôi.", "Could not save. Reopen My documents.")
            }
        }
    }

    private func remove() {
        guard let revision = saved?.revision else { return }
        cancelPreview()
        start(.delete) { _ in
            do {
                try await store.remove(expected: revision)
                cleanupPending = false
                issue = nil
            } catch StudyDocumentIssue.damagedIndex(let damage) {
                markDamaged(damage)
                return
            } catch StudyDocumentIssue.cleanupPending {
                // The index is gone, but don't claim the private bytes are gone.
                cleanupPending = true
                issue = nil
            } catch {
                issue = t("Chưa thể xóa bản lưu.", "Could not delete the saved copy.")
                return
            }
            matches = nil
            saved = nil
            resetFilters()
        }
    }

    private func mark(_ id: String) async throws {
        if memory != nil { temporaryDone.insert(id); return }
        guard let snapshot = saved else { throw StudyDocumentIssue.storage }
        let completed = try await store.complete(id, expected: snapshot.revision)
        saved = StudyDocumentSnapshot(pack: snapshot.pack, revision: snapshot.revision, done: completed,
                                      cleanupPending: snapshot.cleanupPending)
    }
}

private struct StudyPreview: View {
    let pack: StudyPack
    let english: Bool
    let replacing: Bool
    let readOnly: Bool
    let use: (Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var confirm = false
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        NavigationStack {
            SpeaklyList {
                Section {
                    Text(t("\(pack.lessons.count) bài · \(pack.audioCount) MP3 kèm theo",
                           "\(pack.lessons.count) lessons · \(pack.audioCount) embedded MP3s"))
                    if pack.repeated > 0 {
                        Text(t("\(pack.repeated) bài trùng tiêu đề, câu hỏi và câu mẫu. Vẫn giữ vị trí riêng.",
                               "\(pack.repeated) entries repeat a title, question and model. Positions stay separate."))
                    }
                    Text(t("Kiểm tra tiêu đề trước khi mở. Chưa xác nhận MP3 phát được.",
                           "Review the titles before opening. MP3 playback is not verified yet."))
                    Button(t("Chỉ dùng trong phiên này", "Use for this session")) { use(false) }
                        .accessibilityIdentifier("documents.preview.temporary")
                    if !readOnly {
                        Button(replacing ? t("Thay gói đã lưu…", "Replace saved pack…")
                                         : t("Lưu gói trên thiết bị", "Save pack on this device")) {
                            if replacing { confirm = true } else { use(true) }
                        }
                    }
                } footer: {
                    Text(t("Lưu cả nội dung, liên kết nguồn và MP3. Không lưu bản ghi hay phần bạn tự gõ.",
                           "Saving retains lesson content, source links and MP3s, not your recordings or replies."))
                }
                Section(t("Danh sách bài", "Lessons")) {
                    ForEach(pack.lessons) { Text($0.title) }
                }
            }
            .navigationTitle(t("Xem trước", "Preview"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(t("Hủy", "Cancel")) { dismiss() }
                }
            }
            .confirmationDialog(t("Thay gói khác sẽ xóa tiến độ cũ.", "Replacing with a different pack clears previous progress."),
                                isPresented: $confirm, titleVisibility: .visible) {
                Button(t("Thay gói", "Replace"), role: .destructive) { use(true) }
            }
        }
    }
}
#endif
