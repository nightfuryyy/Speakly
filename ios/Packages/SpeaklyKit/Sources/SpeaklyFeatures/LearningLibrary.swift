import Foundation
import Observation
import SpeaklyCore
#if os(iOS)
import SwiftUI
#endif

@MainActor @Observable
public final class LearningShelf {
    @ObservationIgnored let store: any LearningStore
    @ObservationIgnored let onPractice: (@MainActor (String?) -> Void)?
    @ObservationIgnored let routineChanged: (@MainActor (String?) -> Void)?
    @ObservationIgnored let session: (any AIClient)?
    @ObservationIgnored let makeAudio: @MainActor (LearningCard) -> any PracticeAudio
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var loading = false
    public private(set) var catalog: LearningCatalog?
    private(set) var progress = LearningProgress()
    public private(set) var invalidCatalog = false
    public private(set) var committedRoutineDay: String?
    private(set) var readOnly = false
    private(set) var saveFailed = false

    public init(store: any LearningStore, onPractice: (@MainActor (String?) -> Void)? = nil,
         routineChanged: (@MainActor (String?) -> Void)? = nil,
         session: (any AIClient)? = nil, makeAudio: @escaping @MainActor (LearningCard) -> any PracticeAudio) {
        self.routineChanged = routineChanged
        self.store = store
        self.onPractice = onPractice
        self.session = session
        self.makeAudio = makeAudio
    }

    public var didLoadCatalog: Bool { catalog != nil || invalidCatalog }

    public func load() async {
        guard catalog == nil, !loading else { return }
        loading = true
        defer { loading = false }
        invalidCatalog = false
        do {
            let library = try await store.catalog()
            do { progress = try await store.progress() }
            catch { readOnly = true } // Never silently overwrite unreadable progress.
            catalog = library
            committedRoutineDay = progress.nextRoutineDay(in: library)
        } catch {
            invalidCatalog = true
        }
    }

    func change(_ body: (inout LearningProgress) -> Void) {
        let old = progress
        body(&progress)
        guard !readOnly, old != progress || saveFailed else { return }
        let (before, snapshot, dataStore) = (saving, progress, store)
        let update = routineChanged
        let validCatalog = catalog
        saving = Task { [weak self] in
            await before?.value
            do {
                try await dataStore.save(snapshot)
                if let validCatalog {
                    let day = snapshot.nextRoutineDay(in: validCatalog)
                    self?.committedRoutineDay = day
                    update?(day)
                }
                self?.saveFailed = false
            } catch {
                self?.saveFailed = true
            }
        }
    }
}

#if os(iOS)
private extension LearningKind {
    func label(_ english: Bool) -> String {
        switch self {
        case .topic: return english ? "Speak by topic" : "Luyện nói theo chủ đề"
        case .reply: return english ? "Quick replies" : "Hỏi đáp theo chủ đề"
        case .reading: return english ? "Read & understand" : "Đọc và hiểu"
        case .speaking: return english ? "Speaking prompts" : "Luyện trả lời"
        case .vocabulary: return english ? "Work vocabulary" : "Từ vựng công việc"
        case .roleplay: return english ? "Guided roleplay" : "Hội thoại theo vai"
        case .routine: return english ? "Five-minute practice" : "Buổi 5 phút"
        }
    }
}

public struct LearningLibraryScreen: View {
    @State private var shelf: LearningShelf
    @State private var kind: LearningKind
    @State private var goal = ""
    @State private var level = ""
    @State private var query = ""
    @State private var savedOnly = false
    @State private var composing = false
    @State private var selected: String?
    @State private var today = LearningProgress.day(Date())
    @Environment(\.scenePhase) private var scenePhase
    private let english: Bool
    private let initialSentence: String?
    private let initialDeck: String?
    private let entryTopicID: String?
    private let quickEntry: Bool
    @State private var showingCatalog = false
    @State private var openedInitialSentence = false
    @State private var entryDeckID: String?
    private let savedIDs: Set<String>
    private let onBookmark: (@MainActor (String) -> Void)?

    private func isSaved(_ card: LearningCard) -> Bool {
        if onBookmark != nil, let id = card.webSentenceID { return savedIDs.contains(id) }
        return shelf.progress.bookmarks.contains(card.id)
    }

    public init(store: any LearningStore, english: Bool,
                savedIDs: Set<String> = [], onBookmark: (@MainActor (String) -> Void)? = nil,
                initialKind: LearningKind = .topic, initialSentence: String? = nil, initialDeck: String? = nil,
                routineChanged: (@MainActor (String?) -> Void)? = nil,
                onPractice: (@MainActor (String?) -> Void)? = nil, session: (any AIClient)? = nil,
                makeAudio: @escaping @MainActor (LearningCard) -> any PracticeAudio) {
        self.init(shelf: LearningShelf(store: store, onPractice: onPractice,
                                       routineChanged: routineChanged, session: session, makeAudio: makeAudio),
                  english: english, savedIDs: savedIDs, onBookmark: onBookmark,
                  initialKind: initialKind, initialSentence: initialSentence, initialDeck: initialDeck)
    }

    public init(shelf: LearningShelf, english: Bool,
                savedIDs: Set<String> = [], onBookmark: (@MainActor (String) -> Void)? = nil,
                initialKind: LearningKind = .topic, initialSentence: String? = nil, initialDeck: String? = nil,
                entryTopicID: String? = nil, quickEntry: Bool = false) {
        self.english = english
        _kind = State(initialValue: initialKind)
        self.initialSentence = initialSentence
        self.initialDeck = initialDeck
        self.entryTopicID = entryTopicID
        self.quickEntry = quickEntry
        self.savedIDs = savedIDs
        self.onBookmark = onBookmark
        _shelf = State(initialValue: shelf)
    }

    private func text(_ vi: String, _ en: String) -> String { english ? en : vi }

    public var body: some View {
        Group {
            if let library = shelf.catalog {
                if !showingCatalog && (initialSentence != nil || initialDeck != nil || quickEntry) {
                    if let entryDeckID, let deck = library.decks.first(where: { $0.id == entryDeckID }) {
                        practice(deck)
                            .toolbar {
                                if quickEntry {
                                    ToolbarItem(placement: .secondaryAction) {
                                        Button(text("Đổi bài", "Change lesson")) { showingCatalog = true }
                                            .accessibilityIdentifier("library.quick.change")
                                    }
                                    if deck.kind == .reply {
                                        ToolbarItem(placement: .secondaryAction) {
                                            Button(text("Nhập vai", "Roleplay")) { kind = .roleplay; showingCatalog = true }
                                                .accessibilityIdentifier("library.quick.roleplay")
                                        }
                                    }
                                }
                            }
                    } else if openedInitialSentence {
                        ContentUnavailableView(text("Không tìm thấy bài luyện", "Exercise unavailable"), systemImage: "book.closed")
                    } else { ProgressView() }
                } else {
                    browser(library)
                }
            } else if shelf.invalidCatalog {
                ContentUnavailableView {
                    Label(text("Không mở được kho bài", "Lesson library unavailable"), systemImage: "book.closed")
                } description: {
                    Text(text("Kiểm tra lại bản cài Speakly.", "Check your Speakly installation."))
                } actions: {
                    Button(text("Thử lại", "Try again")) { Task { await shelf.load() } }
                }
            } else {
                ProgressView(text("Đang mở kho bài…", "Opening your library…"))
            }
        }
        .navigationTitle(text("Kho bài ngoại tuyến", "Offline library"))
        .navigationDestination(item: $selected) { id in
            if let deck = shelf.catalog?.decks.first(where: { $0.id == id }) {
                practice(deck)
            }
        }
        .sheet(isPresented: $composing) {
            LearningDraftSheet(kind: kind, english: english, makeAudio: shelf.makeAudio)
        }
        .task { await shelf.load() }
        .onChange(of: shelf.catalog != nil, initial: true) { _, loaded in
            guard loaded, !openedInitialSentence else { return }
            if quickEntry, let catalog = shelf.catalog {
                openedInitialSentence = true
                let deck = entryTopicID.map { catalog.replyDeck(for: $0) } ??
                    catalog.entryDeck(for: kind, progress: shelf.progress, today: today)
                entryDeckID = deck?.id
                if entryDeckID == nil { showingCatalog = true }
                return
            }
            if let initialDeck {
                openedInitialSentence = true
                // Previously opened vocabulary decks keep their own saved position.
                entryDeckID = shelf.catalog?.decks.first(where: { $0.kind == .vocabulary && $0.id == initialDeck })?.id
                return
            }
            guard let initialSentence else { return }
            openedInitialSentence = true
            guard let deck = shelf.catalog?.decks.first(where: { $0.kind == .topic &&
                $0.cards.contains(where: { $0.webSentenceID == initialSentence }) }),
                  let position = deck.cards.firstIndex(where: { $0.webSentenceID == initialSentence }) else { return }
            shelf.change { $0.select(position, in: deck) }
            entryDeckID = deck.id
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { today = LearningProgress.day(Date()) }
        }
        .onAppear { today = LearningProgress.day(Date()) }
    }

    private func practice(_ deck: LearningDeck) -> some View {
        LearningSession(shelf: shelf, deck: deck, english: english, isSaved: isSaved) { card in
            if let onBookmark, let webID = card.webSentenceID { onBookmark(webID) }
            else { shelf.change { $0.toggleBookmark(card) } }
        }.id(deck.id)
    }

    private var filters: some View {
        Section {
            Picker(text("Dạng bài", "Practice"), selection: $kind) {
                ForEach(LearningKind.allCases, id: \.self) { item in
                    Text(item.label(english)).tag(item)
                }
            }
            .accessibilityIdentifier("library.kind")
            .onChange(of: kind) { _, _ in
                goal = ""
                level = ""
                savedOnly = false
                query = ""
            }
            if kind == .topic || kind == .reply {
                Picker(text("Mục tiêu", "Goal"), selection: $goal) {
                    Text(text("Tất cả", "All")).tag("")
                    Text(text("Hằng ngày", "Everyday")).tag("everyday")
                    Text(text("Du lịch", "Travel")).tag("travel")
                    Text(text("Công việc", "Work")).tag("work")
                }
                .accessibilityIdentifier("library.goal")
            }
            if kind != .roleplay && kind != .vocabulary {
                Picker(text("Trình độ", "Level"), selection: $level) {
                    Text(text("Tất cả", "All")).tag("")
                    ForEach(["A1", "A2", "B1", "B2"], id: \.self) { Text($0).tag($0) }
                }
                .accessibilityIdentifier("library.level")
            }
            if kind != .routine {
                Toggle(text("Bài có câu đã lưu", "Contains bookmarks"), isOn: $savedOnly)
            }
        }
    }

    private func browser(_ library: LearningCatalog) -> some View {
        let matches = library.matching(kind, goal: goal, level: level, query: query)
            .filter { deck in !savedOnly || deck.cards.contains { isSaved($0) } }
        let due = matches.filter { shelf.progress.due($0, today: today) }
        let remaining = due.isEmpty ? matches : matches.filter { !shelf.progress.due($0, today: today) }
        return List {
            LearningStorageNotice(shelf: shelf, english: english)
            if let last = library.decks.first(where: { $0.id == shelf.progress.lastDeck }) {
                Section(text("Tiếp tục", "Continue")) {
                    Button {
                        selected = last.id
                    } label: {
                        Label(last.kind.label(english) + " · " + last.title.title(english: english),
                              systemImage: "play.circle.fill").frame(minHeight: 44)
                    }
                    .accessibilityIdentifier("library.resume")
                }
            }
            filters
            if kind == .reading || kind == .roleplay {
                Button {
                    composing = true
                } label: {
                    let name = kind == .reading ? text("Tự nhập đoạn đọc", "Use my own passage")
                                               : text("Tự tạo tình huống", "Create a roleplay")
                    Label(name, systemImage: "square.and.pencil").frame(minHeight: 44)
                }
                .accessibilityIdentifier("library.draft.new")
            }
            if matches.isEmpty {
                Section {
                    Text(text("Không có bài phù hợp.", "No matching lessons."))
                    Button(text("Bỏ bộ lọc", "Clear filters")) { query = ""; level = ""; goal = ""; savedOnly = false }
                }
            }
            if !due.isEmpty {
                Section(text("Đến lượt ôn", "Due for review") + " · \(due.count)") {
                    ForEach(due) { row($0) }
                }
            }
            if !remaining.isEmpty {
                Section(kind.label(english) + " · \(remaining.count)") {
                    ForEach(remaining) { row($0) }
                }
            }
        }
        .searchable(text: $query, prompt: text("Tìm bài, cụm từ…", "Search lessons or phrases…"))
    }

    private func row(_ deck: LearningDeck) -> some View {
        let progress = shelf.progress
        let due = progress.due(deck, today: today)
        return Button {
            if savedOnly,
               let slot = deck.cards.firstIndex(where: { isSaved($0) }) {
                shelf.change {
                    if slot >= $0.count(deck) { $0.setTurns(slot + 1, in: deck) }
                    $0.select(slot, in: deck)
                }
            }
            selected = deck.id
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(deck.title.title(english: english)).font(.headline)
                if let label = deck.levelLabel { Text(label).font(.subheadline).foregroundStyle(.secondary) }
                if deck.kind == .routine {
                    Text(due ? (deck.cards[0].recall ?? "") : deck.cards[1].text)
                        .font(.callout).lineLimit(3)
                    if let date = progress.reviewDates[deck.id], !due {
                        Text(text("Ôn ngày ", "Review on ") + date).font(.footnote)
                    }
                }
                if progress.completed.contains(deck.id), !due {
                    Label(text("Đã hoàn thành", "Completed"), systemImage: "checkmark.circle")
                        .font(.footnote)
                } else if progress.cursor[deck.id] != nil {
                    Text(text("Đang học", "In progress") +
                         " · \(progress.index(deck) + 1)/\(progress.count(deck))").font(.footnote)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(text("Mở bài", "Open lesson"))
        .accessibilityIdentifier("library.deck." + deck.id)
    }
}

struct LearningStorageNotice: View {
    let shelf: LearningShelf
    let english: Bool

    var body: some View {
        if shelf.readOnly || shelf.saveFailed {
            Label(english ? "Progress is not being saved. Keep the app open."
                          : "Chưa lưu được tiến độ. Đừng đóng ứng dụng lúc này.",
                  systemImage: "exclamationmark.triangle")
                .font(.callout)
            if !shelf.readOnly {
                Button(english ? "Retry saving" : "Thử lưu lại") { shelf.change { _ in } }
            }
        }
    }
}
#endif
