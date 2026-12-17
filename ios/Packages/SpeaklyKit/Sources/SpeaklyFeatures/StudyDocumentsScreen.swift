#if os(iOS)
import Foundation
import SpeaklyCore
import SwiftUI
import UniformTypeIdentifiers

private struct StudyLaunch: Identifiable {
    let id = UUID()
    let items: [StudyLesson]
    let initial: Int
}

public struct StudyDocumentsScreen: View {
    private let english: Bool
    private let store: any StudyDocumentStore
    private let makeAudio: @MainActor (LearningCard, Data?) -> any PracticeAudio
    @State private var saved: StudyDocumentSnapshot?
    @State private var memory: StudyPack?
    @State private var temporaryDone = Set<String>()
    @State private var filters = StudyFilters()
    @State private var picker = false
    @State private var preview: StudyPack?
    @State private var launch: StudyLaunch?
    @State private var action: Task<Void, Never>?
    @State private var confirmRemoval = false
    @State private var loaded = false
    @State private var readOnly = false
    @State private var issue: String?

    public init(english: Bool, store: any StudyDocumentStore,
                makeAudio: @escaping @MainActor (LearningCard, Data?) -> any PracticeAudio) {
        self.english = english
        self.store = store
        self.makeAudio = makeAudio
    }

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }
    private var active: StudyPack? { memory ?? saved?.pack }
    private var done: Set<String> { memory != nil ? temporaryDone : (saved?.done ?? []) }

    public var body: some View {
        List {
            Section {
                Button { picker = true } label: {
                    Label(t("Nhập bài học từ tệp JSON", "Import lessons from JSON"),
                          systemImage: "square.and.arrow.down").frame(minHeight: 44)
                }
                .accessibilityIdentifier("documents.import")
                if action != nil || !loaded { ProgressView() }
                if let issue {
                    Label(issue, systemImage: "exclamationmark.triangle")
                        .font(.callout).accessibilityIdentifier("documents.error")
                }
            } footer: {
                Text(t("Gói speakly-study-1 · 1–100 bài · tối đa 16 MB. Không tự mở liên kết hay gửi tài liệu cho AI.",
                       "speakly-study-1 · 1–100 lessons · up to 16 MB. Links are never fetched; no AI upload."))
            }
            if let pack = active {
                summary(pack)
                filtersAndLessons(pack)
            } else if loaded {
                ContentUnavailableView(t("Chưa có tài liệu", "No documents yet"),
                                       systemImage: "doc.text",
                                       description: Text(t("Chọn tệp rồi xem trước khi lưu.",
                                                           "Select a file and preview it before saving.")))
            }
        }
        .disabled(action != nil || !loaded)
        .navigationTitle(t("Tài liệu của tôi", "My documents"))
        .searchable(text: $filters.query, prompt: t("Tìm bài hoặc cụm từ", "Find a lesson or phrase"))
        .task {
            guard !loaded else { return }
            defer { loaded = true }
            do { saved = try await store.saved() }
            catch {
                readOnly = true
                issue = t("Không đọc được gói đã lưu. Bạn vẫn có thể mở tệp cho phiên này.",
                          "Saved pack unreadable. You can still open a file for this session.")
            }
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
        .onDisappear { action?.cancel() }
    }

    private func summary(_ pack: StudyPack) -> some View {
        Section {
            Label(memory == nil ? t("Đã lưu trên thiết bị", "Saved on this device")
                                : t("Chỉ dùng trong phiên này", "This session only"),
                  systemImage: memory == nil ? "checkmark.circle" : "clock")
            Text(t("Hoàn tất \(done.count)/\(pack.lessons.count) bài · \(pack.audioCount) MP3",
                   "Completed \(done.count)/\(pack.lessons.count) lessons · \(pack.audioCount) MP3"))
            if memory != nil {
                Button(t("Đóng gói tạm", "Close temporary pack")) {
                    memory = nil
                    temporaryDone = []
                    filters = StudyFilters()
                }
            } else {
                Button(t("Xóa bản lưu trên máy", "Delete device copy"), role: .destructive) {
                    confirmRemoval = true
                }
            }
        }
    }

    @ViewBuilder private func filtersAndLessons(_ pack: StudyPack) -> some View {
        let rows = pack.matching(filters, done: done)
        let categories = Array(Set(pack.lessons.map(\.category))).filter { !$0.isEmpty }.sorted()
        Section {
            Picker(t("Nhóm", "Category"), selection: $filters.category) {
                Text(t("Tất cả", "All")).tag("")
                ForEach(categories, id: \.self) { Text($0).tag($0) }
            }
            Picker(t("Nội dung", "Format"), selection: $filters.type) {
                Text(t("Tất cả", "All")).tag(StudyFormat.all)
                Text("MP3").tag(StudyFormat.audio)
                Text(t("Văn bản", "Text")).tag(StudyFormat.text)
            }
            Picker(t("Trình độ", "Level"), selection: $filters.level) {
                Text(t("Tất cả", "All")).tag("")
                ForEach(["A1", "A2", "B1", "B2"], id: \.self) { Text($0).tag($0) }
            }
            Toggle(t("Chưa hoàn tất", "Unfinished only"), isOn: $filters.unfinished)
        }
        Section(t("Bài phù hợp", "Matches") + " · \(rows.count)") {
            if rows.isEmpty {
                Button(t("Bỏ bộ lọc", "Clear filters")) { filters = StudyFilters() }
            } else {
                Button {
                    let pending = rows.indices.filter { !done.contains(rows[$0].id) }
                    let first = pending.randomElement() ?? rows.indices.randomElement() ?? 0
                    launch = StudyLaunch(items: rows, initial: first)
                } label: {
                    Label(t("Chọn ngẫu nhiên", "Choose at random"), systemImage: "shuffle").frame(minHeight: 44)
                }
                ForEach(rows) { row in
                    Button {
                        if let index = rows.firstIndex(where: { $0.id == row.id }) {
                            launch = StudyLaunch(items: rows, initial: index)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(row.title).font(.headline)
                            Text([row.level, row.category, row.mp3 == nil ? nil : "MP3"]
                                .compactMap { $0 }.joined(separator: " · "))
                                .font(.subheadline).foregroundStyle(.secondary)
                            if done.contains(row.id) {
                                Label(t("Đã hoàn thành", "Completed"), systemImage: "checkmark.circle")
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .accessibilityIdentifier("documents.lesson." + row.id)
                }
            }
        }
    }

    private func prepare(_ file: URL) {
        guard action == nil else { return }
        issue = nil
        action = Task {
            defer { action = nil }
            do {
                let pack = try await store.preview(file: file)
                try Task.checkCancellation()
                preview = pack
            } catch is CancellationError { return }
            catch {
                issue = t("Không nhập được. Kiểm tra định dạng, dung lượng, liên kết nguồn và MP3 trong tệp.",
                          "Import failed. Check the format, size, approved source links and embedded MP3s.")
            }
        }
    }

    private func use(_ pack: StudyPack, retain: Bool) {
        preview = nil
        if !retain {
            memory = pack
            temporaryDone = []
            filters = StudyFilters()
            return
        }
        guard !readOnly, action == nil else { return }
        action = Task {
            defer { action = nil }
            do {
                saved = try await store.retain(pack, expected: saved?.revision)
                memory = nil
                temporaryDone = []
                filters = StudyFilters()
                issue = nil
            } catch {
                issue = t("Chưa lưu được. Hãy mở lại Tài liệu của tôi.", "Could not save. Reopen My documents.")
            }
        }
    }

    private func remove() {
        guard let revision = saved?.revision, action == nil else { return }
        action = Task {
            defer { action = nil }
            do {
                try await store.remove(expected: revision)
                saved = nil
                filters = StudyFilters()
                issue = nil
            } catch { issue = t("Chưa thể xóa bản lưu.", "Could not delete the saved copy.") }
        }
    }

    private func mark(_ id: String) async throws {
        if memory != nil { temporaryDone.insert(id); return }
        guard let snapshot = saved else { throw StudyDocumentIssue.storage }
        let completed = try await store.complete(id, expected: snapshot.revision)
        saved = StudyDocumentSnapshot(pack: snapshot.pack, revision: snapshot.revision, done: completed)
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
            List {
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
