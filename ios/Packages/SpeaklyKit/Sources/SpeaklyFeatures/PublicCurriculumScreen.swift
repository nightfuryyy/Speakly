#if os(iOS)
import Foundation
import SpeaklyCore
import SwiftUI

/// Explicit, anonymous opt-in for one public category at a time. No download
/// is triggered merely by opening this screen, changing tabs or selecting a kind.
public struct PublicCurriculumScreen: View {
    private let english: Bool
    private let source: any PublicCurriculumTransport
    @State private var shelf: LearningShelf
    @State private var cache = PublicCurriculumCache()
    @State private var kind = CurriculumKind.topic
    private nonisolated struct Selection: Hashable, Sendable {
        let id = UUID()
        let deck: LearningDeck?
        let tracks: [InterviewTrack]
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }
    @State private var selection: Selection?
    @State private var request: UUID?
    @State private var failed = false
    @State private var query = ""
    @Environment(\.scenePhase) private var scenePhase

    public init(english: Bool, source: any PublicCurriculumTransport, store: any LearningStore,
                makeAudio: @escaping @MainActor (LearningCard) -> any PracticeAudio) {
        self.english = english
        self.source = source
        _shelf = State(initialValue: LearningShelf(store: store, makeAudio: makeAudio))
    }

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }
    private func title(_ type: CurriculumKind) -> String {
        switch type {
        case .topic: return t("Chủ đề và hỏi đáp", "Topics and replies")
        case .lesson: return t("Luyện trả lời", "Speaking prompts")
        case .situation: return t("Tình huống 5 phút", "Five-minute situations")
        case .passage: return t("Đọc hiểu", "Reading")
        case .interview: return t("Phỏng vấn", "Interviews")
        case .vocabulary: return t("Từ vựng công việc", "Work vocabulary")
        default: return type.rawValue
        }
    }

    public var body: some View {
        Group {
            if let offline = shelf.catalog {
                List {
                    sourcePicker
                    LearningStorageNotice(shelf: shelf, english: english)
                    lessons(cache[kind] ?? PublicCurriculum(offline: offline, kind: kind))
                }
            } else if shelf.invalidCatalog {
                ContentUnavailableView {
                    Label(t("Không mở được kho có sẵn", "Bundled library unavailable"), systemImage: "book.closed")
                } description: {
                    Text(t("Kiểm tra lại bản cài trước khi tải bài.", "Check your installation before downloading lessons."))
                } actions: {
                    Button(t("Thử lại", "Try again")) { Task { await shelf.load() } }
                }
            } else { ProgressView(t("Đang mở kho có sẵn…", "Opening bundled lessons…")) }
        }
        .navigationTitle(t("Bài học công khai", "Public lessons"))
        .navigationBarTitleDisplayMode(.inline)
        .task { await shelf.load() }
        .task(id: request) {
            guard let id = request, let offline = shelf.catalog else { return }
            let selected = kind
            do {
                let updated = try await PublicCurriculum.read(selected, offline: offline, using: source)
                guard !Task.isCancelled, request == id, selected == kind else { return }
                try cache.install(updated)
            } catch {
                guard !Task.isCancelled, request == id, selected == kind else { return }
                failed = true
            }
            if request == id { request = nil }
        }
        .navigationDestination(item: $selection) { choice in
            if let deck = choice.deck {
                LearningSession(shelf: shelf, deck: deck, english: english,
                                isSaved: { shelf.progress.bookmarks.contains($0.id) },
                                bookmark: { card in shelf.change { $0.toggleBookmark(card) } })
                    .id(deck.id)
            } else {
                InterviewScreen(english: english, tracks: choice.tracks, makeAudio: shelf.makeAudio)
            }
        }
        .onDisappear { request = nil }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { request = nil }
        }
    }

    private var sourcePicker: some View {
        Section {
            Picker(t("Dạng bài", "Category"), selection: $kind) {
                ForEach(CurriculumKind.readable, id: \.self) { type in
                    Text(title(type)).tag(type)
                }
            }
            .accessibilityIdentifier("public.kind")
            .onChange(of: kind) { _, _ in request = nil; failed = false; query = "" }
            Text(t("Tải nhóm đã chọn từ speakly-redesign.vigilanthibiscus32.chatgpt.site. Máy chủ thấy địa chỉ IP và nhóm bài, không nhận hồ sơ, khóa API hay bản ghi.",
                   "Fetch this category from speakly-redesign.vigilanthibiscus32.chatgpt.site. The site sees your IP and category, not your profile, API keys or recordings."))
                .font(.callout).foregroundStyle(.secondary)
            if request != nil {
                ProgressView(t("Đang tải (tối đa 30 giây). Bạn vẫn có thể mở bài bên dưới.",
                               "Updating (up to 30 seconds). You can still start a lesson below."))
                Button(t("Hủy tải", "Cancel download"), role: .cancel) { request = nil }
                    .accessibilityIdentifier("public.cancel")
            } else {
                Button {
                    failed = false
                    request = UUID()
                } label: {
                    Label(cache[kind] == nil ? t("Tải nhóm này", "Fetch this category")
                                             : t("Kiểm tra bản mới", "Check for updates"),
                          systemImage: "arrow.down.circle")
                        .frame(minHeight: 44)
                }.accessibilityIdentifier("public.fetch")
            }
            if let current = cache[kind] {
                Label(t("Đã nhận \(current.accepted.count) mục qua \(current.pages) trang. Bỏ qua \(current.skipped) mục.",
                        "Received \(current.accepted.count) items in \(current.pages) pages. Skipped \(current.skipped)."),
                      systemImage: "checkmark.circle").accessibilityIdentifier("public.received")
                Text(t("Danh sách kết hợp với bài có sẵn. Bài tải về chỉ được giữ trong bộ nhớ của màn hình này.",
                       "Combined with bundled lessons. Downloads only stay in memory while this screen is open."))
                    .font(.caption)
                Button(t("Bỏ dữ liệu tải tạm, dùng kho có sẵn", "Clear temporary lessons and use bundled content")) {
                    request = nil
                    cache.clear()
                    failed = false
                }.accessibilityIdentifier("public.offline")
            } else {
                Label(t("Đang dùng kho có sẵn", "Using bundled content"), systemImage: "book.closed")
                    .accessibilityIdentifier("public.bundled")
            }
            if failed {
                Text(cache[kind] == nil
                     ? t("Chưa nhận được bài hợp lệ. Bạn vẫn có thể học với kho có sẵn.",
                         "No usable public lessons. Your bundled lessons are still available.")
                     : t("Không cập nhật được. Giữ nguyên bản tải tốt gần nhất.",
                         "Could not refresh. Keeping the last good download."))
                    .accessibilityIdentifier("public.failed")
            }
        } footer: {
            Text(t("Kho công khai chỉ gồm các nhóm trên. Phim, video, hội thoại và nhạc không tải tại đây. Tiến độ ở đây lưu riêng trên máy.",
                   "Only the listed categories are available here, not films, videos, media dialogues or songs. Progress here stays separate and local."))
        }
    }

    @ViewBuilder
    private func lessons(_ snapshot: PublicCurriculum) -> some View {
        if kind == .interview {
            Section(title(kind)) {
                Button {
                    request = nil
                    selection = Selection(deck: nil, tracks: snapshot.tracks)
                } label: {
                    Label(t("Chọn trong \(snapshot.tracks.count) nhóm phỏng vấn",
                            "Choose from \(snapshot.tracks.count) interview tracks"),
                          systemImage: "person.2")
                }
            }
        } else {
            let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
            let rows = snapshot.decks.filter { item in
                needle.isEmpty || item.title.en.localizedStandardContains(needle)
                    || item.title.vi.localizedStandardContains(needle)
                    || item.cards.contains { $0.text.localizedStandardContains(needle) }
            }
            let today = LearningProgress.day(Date())
            let due = rows.filter { shelf.progress.due($0, today: today) }
            let rest = due.isEmpty ? rows : rows.filter { !shelf.progress.due($0, today: today) }
            Section {
                TextField(t("Tìm tiêu đề hoặc câu", "Find a title or sentence"), text: $query)
                    .accessibilityIdentifier("public.search")
                if rows.isEmpty {
                    Text(t("Chưa có bài phù hợp", "No matching lessons"))
                        .accessibilityIdentifier("public.empty")
                }
                if let last = shelf.progress.lastDeck, belongs(last),
                   !snapshot.decks.contains(where: { $0.id == last }) {
                    Text(t("Bài đang học không có trong nguồn này. Tiến độ vẫn còn trên máy.",
                           "Your last lesson is missing from this source. Its position is preserved."))
                }
            }
            if !due.isEmpty {
                Section(t("Đến lượt ôn", "Due for review")) {
                    ForEach(due) { row($0) }
                }
            }
            if !rest.isEmpty {
                Section(title(kind) + " · \(rest.count)") {
                    ForEach(rest) { row($0) }
                }
            }
        }
    }

    private func belongs(_ id: String) -> Bool {
        if kind == .topic { return id.hasPrefix("topic:") || id.hasPrefix("reply:topic:") }
        if kind == .situation { return id.hasPrefix("routine:") }
        return id.hasPrefix(kind.rawValue + ":")
    }

    private func row(_ deck: LearningDeck) -> some View {
        Button {
            // Invalidate this refresh before navigating. Never exchange a lesson
            // the learner has already chosen for a newer page with the same ID.
            request = nil
            selection = Selection(deck: deck, tracks: [])
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                if deck.kind == .reply { Text(t("Hỏi đáp", "Quick replies")).font(.caption) }
                Text(deck.title.title(english: english)).font(.headline)
                if let label = deck.levelLabel { Text(label).font(.caption) }
                if shelf.progress.lastDeck == deck.id {
                    Text(t("Tiếp tục", "Continue")).font(.caption)
                } else if shelf.progress.completed.contains(deck.id) {
                    Text(t("Đã hoàn thành", "Completed")).font(.caption)
                }
            }.frame(minHeight: 44)
        }
        .accessibilityIdentifier("public.lesson." + deck.id)
    }
}
#endif
