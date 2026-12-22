#if os(iOS)
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// Explicit, anonymous opt-in for one public category at a time. No download
/// is triggered merely by opening this screen, changing tabs or selecting a kind.
public struct PublicCurriculumScreen: View {
    private let english: Bool
    private let source: any PublicCurriculumTransport
    @State private var shelf: LearningShelf
    private let curriculum: PublicSourceSelection
    @State private var media: MediaSession?
    @State private var kind = CurriculumKind.topic
    private nonisolated struct Selection: Hashable, Sendable {
        let id = UUID()
        let deck: LearningDeck?
        let tracks: [InterviewTrack]
        var online = false
        var publicTrackIDs = Set<String>()
        static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
        func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }
    @State private var selection: Selection?
    @State private var request: UUID?
    @State private var failed = false
    @State private var query = ""
    @FocusState private var searching: Bool
    @Environment(\.scenePhase) private var scenePhase

    public init(english: Bool, source: any PublicCurriculumTransport, store: any LearningStore,
                curriculum: PublicSourceSelection? = nil, makeMedia: (@MainActor () -> any MediaPracticeService)? = nil,
                makeAudio: @escaping @MainActor (LearningCard) -> any PracticeAudio) {
        self.english = english
        self.source = source
        self.curriculum = curriculum ?? PublicSourceSelection()
        _media = State(initialValue: makeMedia.map { MediaSession(service: $0()) })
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
        case .film: return t("Câu theo phim", "Film lines")
        case .dialogue: return t("Hội thoại nghe chép", "Dictation dialogues")
        case .song: return t("Bài hát", "Songs")
        case .watch: return t("Nguồn xem thêm", "Watch sources")
        case .ipa: return t("Hướng dẫn IPA", "IPA guides")
        case .word: return t("Từ dễ nhầm", "Tricky words")
        case .stress: return DrillMode.stress.title(english)
        case .endings: return DrillMode.endings.title(english)
        case .linking: return DrillMode.linking.title(english)
        }
    }

    public var body: some View {
        Group {
            if let offline = shelf.catalog {
                SpeaklyList {
                    sourcePicker
                    LearningStorageNotice(shelf: shelf, english: english)
                    if CurriculumKind.media.contains(kind) { mediaLessons }
                    else if CurriculumKind.pronunciation.contains(kind) {
                        Section(title(kind)) {
                            Text(t("Mở Kho bài → Phát âm để luyện nhóm này.",
                                   "Open Library → Pronunciation to practice this category."))
                        }
                    }
                    else { lessons(curriculum.snapshot(kind) ?? PublicCurriculum(offline: offline, kind: kind)) }
                }
                .scrollDismissesKeyboard(.interactively)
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
        .toolbar {
            // Source actions must remain accessible while a filtered result is
            // on screen. A List recycles the offscreen section above search.
            ToolbarItemGroup(placement: .topBarTrailing) {
                if shelf.catalog != nil { sourceActions }
            }
        }
        .task { await shelf.load(); await media?.load() }
        .task(id: request) {
            guard let id = request, let offline = shelf.catalog else { return }
            let selected = kind
            do {
                let updated = try await PublicCurriculum.read(selected, offline: offline, using: source)
                guard !Task.isCancelled, request == id, selected == kind else { return }
                try curriculum.install(updated, ticket: id)
            } catch {
                guard !Task.isCancelled, request == id, selected == kind else { return }
                curriculum.cancel(selected, ticket: id)
                failed = true
            }
            if request == id { request = nil }
        }
        .navigationDestination(item: $selection) { choice in
            if let deck = choice.deck {
                LearningSession(shelf: shelf, deck: deck, english: english,
                                isSaved: { shelf.progress.bookmarks.contains($0.id) }, online: choice.online,
                                bookmark: { card in shelf.change { $0.toggleBookmark(card) } })
                    .id(deck.id)
            } else {
                InterviewScreen(english: english, tracks: choice.tracks, publicTrackIDs: choice.publicTrackIDs,
                                makeAudio: shelf.makeAudio)
            }
        }
        .onDisappear { searching = false; cancel(kind); media?.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { media?.stop() }
            if phase == .background { cancel(kind) }
        }
        .onChange(of: curriculum.preferred) { _, choice in
            if choice == .bundled { cancel(kind); failed = false }
        }
    }

    private func cancel(_ category: CurriculumKind) {
        if let request { curriculum.cancel(category, ticket: request) }
        request = nil
    }

    @ViewBuilder private var sourceActions: some View {
        if curriculum.preferred == .online {
            Button {
                searching = false
                cancel(kind)
                curriculum.select(.bundled)
                failed = false
            } label: {
                Image(systemName: "book.closed").frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel(t("Dùng kho có sẵn và xóa bài tải tạm", "Use bundled lessons and clear downloads"))
            .accessibilityIdentifier("public.offline")
        }
        if request != nil {
            Button {
                cancel(kind)
            } label: {
                Image(systemName: "xmark.circle").frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel(t("Hủy tải", "Cancel download"))
            .accessibilityIdentifier("public.cancel")
        } else {
            Button {
                searching = false
                failed = false
                request = curriculum.beginFetch(kind)
            } label: {
                Image(systemName: "arrow.down.circle").frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityLabel(curriculum.snapshot(kind) == nil ? t("Tải nhóm này", "Fetch this category")
                                                                : t("Kiểm tra bản mới", "Check for updates"))
            .accessibilityIdentifier("public.fetch")
        }
    }

    private var sourcePicker: some View {
        Section {
            Picker(t("Dạng bài", "Category"), selection: $kind) {
                ForEach(media == nil ? CurriculumKind.readable + CurriculumKind.pronunciation : CurriculumKind.loadable, id: \.self) { type in
                    Text(title(type)).tag(type)
                }
            }
            .accessibilityIdentifier("public.kind")
            .onChange(of: kind) { previous, _ in
                searching = false; cancel(previous); failed = false; query = ""
            }
            Text(t("Tải từ \(ServiceHosts.site). Máy chủ chỉ thấy địa chỉ IP và nhóm bài.",
                   "Downloads from \(ServiceHosts.site). The site sees only your IP and category."))
                .font(.callout).foregroundStyle(SpeaklyWeb.muted)
            if request != nil {
                ProgressView(t("Đang tải (tối đa 30 giây). Bạn vẫn có thể mở bài bên dưới.",
                               "Updating (up to 30 seconds). You can still start a lesson below."))
            }
            if let current = curriculum.snapshot(kind) {
                Label(t("Đã nhận \(current.accepted.count) mục qua \(current.pages) trang. Bỏ qua \(current.skipped) mục.",
                        "Received \(current.accepted.count) items in \(current.pages) pages. Skipped \(current.skipped)."),
                      systemImage: "checkmark.circle").accessibilityIdentifier("public.received")
                Text(t("Các màn tương ứng dùng bài tải tương thích, cùng bài có sẵn. Nội dung tải chỉ giữ đến khi thoát ứng dụng.",
                       "Supported screens use compatible downloads alongside bundled lessons. Downloads stay in memory only until the app closes."))
                    .font(.caption)
            } else {
                Label(t("Đang dùng kho có sẵn", "Using bundled content"), systemImage: "book.closed")
                    .accessibilityIdentifier("public.bundled")
            }
            if failed {
                Text(curriculum.snapshot(kind) == nil
                     ? t("Chưa nhận được bài hợp lệ. Bạn vẫn có thể học với kho có sẵn.",
                         "No usable public lessons. Your bundled lessons are still available.")
                     : t("Không cập nhật được. Giữ nguyên bản tải tốt gần nhất.",
                         "Could not refresh. Keeping the last good download."))
                    .accessibilityIdentifier("public.failed")
            }
        } footer: {
            if CurriculumKind.pronunciation.contains(kind) {
                Text(t("Chỉ tải hướng dẫn cho bài khớp với kho có sẵn. Mẫu nghe dùng âm thanh có sẵn hoặc giọng trên máy.",
                       "Only matching lessons use downloaded guidance. Examples use bundled audio or the device voice."))
            } else {
                Text(t("Chỉ tải văn bản; bài nghe dùng giọng trên máy.",
                       "Text only; listening uses the device voice."))
            }
        }
    }

    @ViewBuilder
    private func lessons(_ snapshot: PublicCurriculum) -> some View {
        if kind == .interview {
            Section(title(kind)) {
                Button {
                    cancel(kind)
                    selection = Selection(deck: nil, tracks: snapshot.tracks, publicTrackIDs: snapshot.publicTrackIDs)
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
                    .focused($searching).submitLabel(.done)
                    .onSubmit { searching = false }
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
            searching = false
            cancel(kind)
            selection = Selection(deck: deck, tracks: [], online: curriculum.snapshot(kind)?.publicDeckIDs.contains(deck.id) == true)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                if deck.kind == .reply { Text(t("Hỏi đáp", "Quick replies")).font(.caption) }
                Text(deck.title.title(english: english)).font(.headline)
                PublicLessonSourceLabel(online: curriculum.snapshot(kind)?.publicDeckIDs.contains(deck.id) == true, english: english)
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
    @ViewBuilder private var mediaLessons: some View {
        if let media, let bundled = media.library {
            let library = bundled.preferringPublic(curriculum.downloads)
            switch kind {
            case .film:
                Section(title(kind)) {
                    ForEach(library.films) { film in
                        NavigationLink {
                            MediaFilmScreen(film: film, session: media, english: english, library: library)
                        } label: { mediaRow(film.title, id: film.id) }
                    }
                }
            case .dialogue:
                Section(title(kind)) {
                    ForEach(library.dialogues) { dialogue in
                        NavigationLink {
                            MediaDictationScreen(library: library, session: media, english: english, review: nil,
                                                 initialDialogueID: dialogue.id)
                        } label: {
                            mediaRow(dialogue.title == "Public dialogue" ? t("Hội thoại công khai", "Public dialogue")
                                     : dialogue.title, id: dialogue.id)
                        }
                    }
                }
            case .song:
                Section(title(kind)) {
                    ForEach(library.songs) { song in
                        NavigationLink { MediaSongScreen(song: song, session: media, english: english) }
                        label: { mediaRow(song.title, id: song.id) }
                    }
                }
            case .watch:
                NavigationLink {
                    MediaWatchScreen(library: library, english: english)
                } label: { Label(title(kind), systemImage: "arrow.up.forward.app") }
            default: EmptyView()
            }
        } else if media?.loadFailed == true {
            Button(t("Mở lại kho nghe có sẵn", "Retry bundled media")) { Task { await media?.load() } }
        } else {
            ProgressView(t("Đang mở kho nghe…", "Opening media library…"))
        }
    }

    private func mediaRow(_ title: String, id: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: title).font(.headline)
            PublicLessonSourceLabel(online: MediaLibrary.isPublic(id), english: english)
        }
        .accessibilityIdentifier("public.lesson." + id)
    }

}
#endif
