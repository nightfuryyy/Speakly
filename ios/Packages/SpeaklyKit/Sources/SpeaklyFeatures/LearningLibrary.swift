import Foundation
import Observation
import SpeaklyCore
#if os(iOS)
import SpeaklyDesign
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

    public var hasRoutineInProgress: Bool {
        catalog?.decks.contains { $0.kind == .routine && $0.id == progress.activeRoutine && progress.cursor[$0.id] != nil } == true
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

    public func reloadAfterTransfer() async {
        // An earlier, queued UI save cannot overwrite groups just restored in
        // Files: the shared store compares their revision before writing.
        if catalog == nil { await load() }
        await saving?.value
        guard let catalog else { return }
        do {
            progress = try await store.progress()
            committedRoutineDay = progress.nextRoutineDay(in: catalog)
            routineChanged?(committedRoutineDay)
            readOnly = false
            saveFailed = false
        } catch { readOnly = true; saveFailed = true }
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
    private let curriculum: PublicSourceSelection?
    private let initialDeck: String?
    private let entryTopicID: String?
    private let quickEntry: Bool
    private let preferDue: Bool
    private let studioShelf: (any StudioShelf)?
    private let documents: (@MainActor () -> AnyView)?
    @State private var openingDocuments = false
    @State private var savedConversations = false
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
                entryTopicID: String? = nil, quickEntry: Bool = false, preferDue: Bool = false, studioShelf: (any StudioShelf)? = nil,
                documents: (@MainActor () -> AnyView)? = nil, curriculum: PublicSourceSelection? = nil) {
        self.english = english
        _kind = State(initialValue: initialKind)
        self.initialSentence = initialSentence
        self.initialDeck = initialDeck
        self.entryTopicID = entryTopicID
        self.quickEntry = quickEntry
        self.preferDue = preferDue
        self.studioShelf = studioShelf
        self.documents = documents
        self.curriculum = curriculum
        self.savedIDs = savedIDs
        self.onBookmark = onBookmark
        _shelf = State(initialValue: shelf)
    }

    private func text(_ vi: String, _ en: String) -> String { english ? en : vi }

    private var sharedCatalog: LearningCatalog? {
        guard let local = shelf.catalog else { return nil }
        // Exact links, bookmarks and notification-driven scheduled practice
        // always resolve on their original bundled identity.
        guard initialSentence == nil, initialDeck == nil, !preferDue, let curriculum else { return local }
        return local.preferringPublic(curriculum.downloads)
    }

    private var publicDeckIDs: Set<String> {
        guard let local = shelf.catalog, let curriculum, initialSentence == nil, initialDeck == nil, !preferDue
        else { return [] }
        return Set(curriculum.downloads.flatMap { $0.compatibleDecks(with: local).map(\.id) })
    }

    public var body: some View {
        Group {
            if let library = sharedCatalog {
                if !showingCatalog && (initialSentence != nil || initialDeck != nil || quickEntry) {
                    if let entryDeckID, let deck = library.decks.first(where: { $0.id == entryDeckID }) {
                        practice(deck)
                            .toolbar {
                                if quickEntry {
                                    ToolbarItem(placement: .topBarTrailing) {
                                        Menu {
                                            Button(text("Đổi bài", "Change lesson")) { showingCatalog = true }
                                                .accessibilityIdentifier("library.quick.change")
                                            if deck.kind == .reading, documents != nil {
                                                Button(text("Tài liệu của tôi", "My documents")) { openingDocuments = true }
                                                    .accessibilityIdentifier("library.quick.documents")
                                            }
                                            if deck.kind == .reply {
                                                Button(text("Nhập vai", "Roleplay")) { kind = .roleplay; showingCatalog = true }
                                                    .accessibilityIdentifier("library.quick.roleplay")
                                                if studioShelf != nil {
                                                    Button(text("Tình huống đã tạo", "Saved speaking scenarios")) { savedConversations = true }
                                                        .accessibilityIdentifier("library.quick.generated")
                                                }
                                            }
                                        } label: { Label(text("Chọn bài", "Lesson options"), systemImage: "list.bullet") }
                                        .accessibilityIdentifier("library.quick.options")
                                    }
                                }
                            }
                    } else if openedInitialSentence {
                        ContentUnavailableView(text("Không tìm thấy bài luyện", "Exercise unavailable"), systemImage: "book.closed")
                            .speaklyStatePage()
                    } else { ProgressView().speaklyStatePage() }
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
                .speaklyStatePage()
            } else {
                ProgressView(text("Đang mở kho bài…", "Opening your library…")).speaklyStatePage()
            }
        }
        .navigationTitle(text("Luyện nói và nghe", "Speaking and listening"))
        .navigationDestination(item: $selected) { id in
            if let deck = sharedCatalog?.decks.first(where: { $0.id == id }) {
                practice(deck)
            }
        }
        .sheet(isPresented: $openingDocuments) {
            NavigationStack {
                documents?()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(text("Đóng", "Close")) { openingDocuments = false }
                        }
                    }
            }
        }
        .sheet(isPresented: $savedConversations) {
            if let studioShelf { SavedConversationShelf(studio: studioShelf, english: english, onPractice: shelf.onPractice, makeAudio: shelf.makeAudio) }
        }
        .sheet(isPresented: $composing) {
            LearningDraftSheet(kind: kind, english: english, onPractice: shelf.onPractice, makeAudio: shelf.makeAudio)
        }
        .task { await shelf.load() }
        .onChange(of: shelf.catalog != nil, initial: true) { _, loaded in
            guard loaded, !openedInitialSentence else { return }
            if quickEntry, let catalog = sharedCatalog {
                openedInitialSentence = true
                let deck: LearningDeck?
                if let entryTopicID { deck = catalog.replyDeck(for: entryTopicID) }
                else { deck = catalog.entryDeck(for: kind, progress: shelf.progress, today: today, preferDue: preferDue) }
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
        LearningSession(shelf: shelf, deck: deck, english: english, isSaved: isSaved, online: curriculum?.preferred == .online ? publicDeckIDs.contains(deck.id) : nil) { card in
            if let onBookmark, let webID = card.webSentenceID { onBookmark(webID) }
            else { shelf.change { $0.toggleBookmark(card) } }
        }.id(deck.id)
    }

    private var libraryPreferences: SpeakingLibraryFilters {
        shelf.progress.speakingFilters ?? SpeakingLibraryFilters()
    }

    private func preference<Value>(_ key: WritableKeyPath<SpeakingLibraryFilters, Value?>,
                                   _ fallback: Value) -> Binding<Value> {
        Binding(get: { libraryPreferences[keyPath: key] ?? fallback }, set: { value in
            shelf.change {
                var prefs = $0.speakingFilters ?? SpeakingLibraryFilters()
                prefs[keyPath: key] = value
                $0.speakingFilters = prefs
            }
        })
    }

    private var filterQuery: Binding<String> {
        guard kind == .speaking else { return $query }
        let saved = preference(\.query, "")
        return Binding(get: { saved.wrappedValue }, set: { saved.wrappedValue = InterviewProfile.clip($0, 100) })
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
                Picker(text("Trình độ", "Level"), selection: kind == .speaking ? preference(\.level, "") : $level) {
                    Text(text("Tất cả", "All")).tag("")
                    ForEach(["A1", "A2", "B1", "B2"], id: \.self) { Text($0).tag($0) }
                }
                .accessibilityIdentifier("library.level")
            }
            if kind == .speaking {
                let available = sharedCatalog?.decks.filter { $0.kind == .speaking } ?? []
                let categories = Set(available.map { $0.studyCategory ?? "Công việc" }).sorted()
                Picker(text("Danh mục", "Category"), selection: preference(\.category, "")) {
                    Text(text("Tất cả", "All")).tag("")
                    ForEach(categories, id: \.self) { Text($0).tag($0) }
                }
                Picker(text("Nguồn nghe", "Audio source"), selection: preference(\.type, "")) {
                    Text(text("Tất cả", "All")).tag("")
                    Text(text("Bản thu gốc", "Original recording")).tag("audio")
                    Text(text("Văn bản", "Text")).tag("text")
                }
                Toggle(text("Chưa hoàn thành", "Unfinished only"), isOn: preference(\.unfinished, false))
                    .accessibilityIdentifier("library.speaking.unfinished")
            }
            if kind != .routine {
                Toggle(text("Bài có câu đã lưu", "Contains bookmarks"), isOn: $savedOnly)
            }
        }
    }

    private func browser(_ library: LearningCatalog) -> some View {
        let list = kind == .speaking
            ? library.speakingLessons(libraryPreferences, completed: shelf.progress.completed)
            : library.matching(kind, goal: goal, level: level, query: query)
        let matches = savedOnly ? list.filter { deck in deck.cards.contains { isSaved($0) } } : list
        let online = publicDeckIDs
        let progress = shelf.progress
        // Compute each deadline once, preserving catalog order within each section.
        var due: [LearningDeck] = [], downloaded: [LearningDeck] = [], bundled: [LearningDeck] = []
        for deck in matches {
            if progress.due(deck, today: today) { due.append(deck) }
            else if online.contains(deck.id) { downloaded.append(deck) }
            else { bundled.append(deck) }
        }
        return SpeaklyList {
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
            if kind == .speaking {
                let completedCount = matches.reduce(0) { $0 + (progress.completed.contains($1.id) ? 1 : 0) }
                Text(text("\(matches.count) bài phù hợp · \(completedCount) đã học",
                          "\(matches.count) matching lessons · \(completedCount) completed"))
                    .font(.subheadline)
                Button {
                    guard let deck = LearningCatalog.randomSpeakingPrompt(in: matches, completed: shelf.progress.completed) else { return }
                    shelf.change { $0.select(0, in: deck) }
                    selected = deck.id
                } label: {
                    Label(text("Chọn câu ngẫu nhiên", "Choose a random prompt"), systemImage: "shuffle")
                        .frame(minHeight: 44)
                }
                .disabled(matches.isEmpty)
                .accessibilityIdentifier("library.speaking.random")
            }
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
                    Button(text("Bỏ bộ lọc", "Clear filters")) {
                        query = ""; level = ""; goal = ""; savedOnly = false
                        if kind == .speaking { shelf.change { $0.speakingFilters = SpeakingLibraryFilters() } }
                    }
                }
            }
            if !due.isEmpty {
                Section(text("Đến lượt ôn", "Due for review") + " · \(due.count)") {
                    ForEach(due) { row($0, online: online.contains($0.id), due: true) }
                }
            }
            if !downloaded.isEmpty {
                Section(text("Bài công khai đã tải", "Downloaded public lessons") + " · \(downloaded.count)") {
                    ForEach(downloaded) { row($0, online: true) }
                }
            }
            if !bundled.isEmpty {
                Section(kind.label(english) + " · \(bundled.count)") {
                    ForEach(bundled) { row($0, online: false) }
                }
            }
        }
        .searchable(text: filterQuery, prompt: text("Tìm bài, cụm từ…", "Search lessons or phrases…"))
    }

    private func row(_ deck: LearningDeck, online: Bool, due: Bool = false) -> some View {
        let progress = shelf.progress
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
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(deck.title.title(english: english)).font(SpeaklyWeb.wordmarkFont)
                        .foregroundStyle(SpeaklyWeb.ink)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward").font(.footnote)
                        .foregroundStyle(SpeaklyWeb.muted).accessibilityHidden(true)
                }
                if let label = deck.levelLabel { Text(label).speaklyStep() }
                if curriculum?.preferred == .online { PublicLessonSourceLabel(online: online, english: english) }
                if deck.kind == .routine {
                    Text(due ? (deck.cards[0].recall ?? "") : deck.cards[1].text)
                        .font(.callout).lineLimit(3)
                    if let date = progress.reviewDates[deck.id], !due {
                        Text(text("Ôn ngày ", "Review on ") + date).font(.footnote)
                    }
                }
                if progress.completed.contains(deck.id), !due {
                    Label(text("Đã hoàn thành", "Completed"), systemImage: "checkmark.circle.fill")
                        .font(.footnote).foregroundStyle(SpeaklyWeb.emerald)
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
