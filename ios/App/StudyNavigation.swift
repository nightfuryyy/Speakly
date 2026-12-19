#if !INSTALL_A
import SpeaklyCore
import SpeaklyDesign
import SpeaklyFeatures
import SpeaklyServices
import SwiftUI

struct StudyNavigation: View {
    let model: PracticeModel
    let review: ReviewModel
    let reminders: ReviewReminderModel
    let store: ReviewSnapshotStore
    let directory: URL
    let ai: any AIClient
    let studio: any StudioShelf
    let learningStore: LearningFileStore
    let learningShelf: LearningShelf
    let english: Bool

    private enum Tab { case today, library, review, progress, advanced }
    private nonisolated enum LibraryRoute: Hashable {
        case lessons, reading, conversation, routine, sounds, media, track, youtube, studio, interview, documents, online
        case ipa, words, rhythm
        case sentence(String), vocabulary(String)

        var sentenceID: String? {
            if case let .sentence(id) = self { return id }
            return nil
        }

        var vocabularyDeckID: String? {
            if case let .vocabulary(id) = self { return id }
            return nil
        }

        var learningKind: LearningKind {
            switch self {
            case .reading: .reading
            case .routine: .routine
            case .conversation: .roleplay
            case .vocabulary: .vocabulary
            default: .topic
            }
        }
    }

    private nonisolated enum PracticeSheet: Hashable, Identifiable {
        case lesson(LibraryRoute), saved, topics
        var id: Self { self }
    }

    #if DEBUG && targetEnvironment(simulator)
    @State private var lessonFixtures = SimulatorLessonFixtures.make()
    #endif
    @State private var assistant = false
    @State private var selected: Tab = .today
    @State private var settings = false
    @State private var practiceSheet: PracticeSheet?
    @State private var shortcutReviewPath: [ReviewRoute] = []
    @AppStorage("speakly.locale") private var language = "vi"
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var libraryPath = NavigationPath()
    @State private var advancedBusy = false
    @State private var diagnostics = SessionDiagnostics()
    @State private var aiEpoch: UInt64 = 0
    @State private var reviewPath: [ReviewRoute] = []
    @State private var transferActive = false
    @State private var reviewEditing = false
    @Environment(\.timeZone) private var timeZone

    private func root(_ name: String) -> URL { Bundle.main.bundleURL.appendingPathComponent(name) }
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    private var controlsAvailable: Bool {
        model.mode == .idle && !advancedBusy && !reviewEditing && !transferActive && !review.saving
    }

    // Preserve the five real native tab bar items (VoiceOver selected-tab semantics, safe-area,
    // keyboard avoidance and an independent navigation history for each destination).
    private var tabs: some View {
        TabView(selection: $selected) {
            todayTab
            libraryTab
            reviewTab
            progressTab
            advancedTab
        }
        .tint(SpeaklyWeb.accent)
    }

    private var todayTab: some View {
        NavigationStack {
            today
                .toolbar(.hidden, for: .navigationBar)
                .safeAreaInset(edge: .top, spacing: 0) { masthead(for: .today) }
        }
        .studyTab(t("Hôm nay", "Today"), icon: "mic", tag: Tab.today)
    }

    private var libraryTab: some View {
        NavigationStack(path: $libraryPath) {
            library
                .toolbar(.hidden, for: .navigationBar)
                .safeAreaInset(edge: .top, spacing: 0) { masthead(for: .library) }
                .navigationDestination(for: LibraryRoute.self) { route in
                    destination(route).toolbar(.visible, for: .navigationBar)
                }
        }
        .studyTab(t("Kho bài", "Library"), icon: "books.vertical", tag: Tab.library)
    }

    private var reviewTab: some View {
        // Leave the system search drawer available on the Review root.
        NavigationStack(path: $reviewPath) {
            ReviewScreen(model: review, english: english, makeAudio: {
                DevicePronunciationAudio(root: root("Pronunciation"))
            }, openOrigin: { reviewPath.append(.origin($0)) },
               onEditing: { reviewEditing = $0 })
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: ReviewRoute.self) { route in reviewDestination(route) }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if reviewPath.isEmpty { masthead(for: .review) }
        }
        .onChange(of: reviewPath) { _, route in
            if route.last != .transfer { transferActive = false }
        }
        .studyTab(t("Ôn tập", "Review"), icon: "square.3.layers.3d", tag: Tab.review)
    }

    private var progressTab: some View {
        let openTopic: ((String) -> Void)?
        if learningShelf.catalog != nil, model.practice != nil {
            openTopic = { (id: String) in openProgressTopic(id) }
        } else {
            openTopic = nil
        }
        return NavigationStack {
            ReviewProgressScreen(model: review, english: english, openTopic: openTopic)
                .toolbar(.hidden, for: .navigationBar)
                .safeAreaInset(edge: .top, spacing: 0) { masthead(for: .progress) }
        }
        .studyTab(t("Tiến độ", "Progress"), icon: "chart.bar", tag: Tab.progress)
    }

    private var advancedTab: some View {
        NavigationStack {
            AdvancedPracticeScreen(
                english: english,
                audio: DevicePronunciationAudio(root: root("Pronunciation")),
                shadow: DeviceAdvancedShadow(),
                onBusy: { advancedBusy = $0 }
            )
            .toolbar(.hidden, for: .navigationBar)
            .safeAreaInset(edge: .top, spacing: 0) { masthead(for: .advanced) }
        }
        .studyTab(t("Nâng cao", "Advanced"), icon: "trophy", tag: Tab.advanced)
    }

    var body: some View {
        tabs
        .sheet(isPresented: $settings) {
            NavigationStack {
                InstallProbe(reminders: reminders, ai: ai, diagnostics: diagnostics)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(t("Xong", "Done")) { settings = false }
                        }
                    }
            }
        }
        .sheet(isPresented: $assistant) {
            NavigationStack {
                StudioRoute(english: english, client: ai, shelf: studio, context: assistantContext,
                            mediaRoot: root("Media"))
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button(t("Xong", "Done")) { assistant = false }
                                .tint(.primary)
                        }
                    }
            }
        }
        .sheet(item: $practiceSheet, onDismiss: {
            shortcutReviewPath = []
            transferActive = false
            reviewEditing = false
        }) { sheet in
            shortcutSheet(sheet)
                .interactiveDismissDisabled(transferActive || reviewEditing)
        }
        .modifier(ManagedInviteFlow(ai: ai, english: english) { aiEpoch &+= 1 })
        .environment(review)
        .environment(\.speaklyAISettingsEpoch, aiEpoch)
        .onChange(of: settings || assistant) { _, visible in
            if !visible { aiEpoch &+= 1 }
        }
        .onChange(of: model.problem) { _, issue in
            if let issue { diagnostics.add(.init(issue)) }
        }
        .onChange(of: model.storageWarning) { _, failed in
            if failed { diagnostics.add(.position) }
        }
        .onChange(of: review.issue) { _, error in
            if let error { diagnostics.add(.init(error)) }
        }
        .onChange(of: reminders.phase) { _, state in
            if state == .failed { diagnostics.add(.reminder) }
        }
        .task {
            if review.page == nil { review.refresh() }
            await learningShelf.load()
        }
        .onChange(of: nextReviewDate, initial: true) { _, next in
            reminders.updateDeadline(next, english: english)
        }
        .reviewReminderLifecycle(model: reminders, english: english, canOpenReview: safeToOpenReview) {
            openScheduledReview()
        }
    }

    private var routineDue: Date? {
        learningShelf.committedRoutineDay.flatMap { LearningProgress.startOfDay($0, timeZone: timeZone) }
    }

    private var nextReviewDate: Date? {
        [review.page?.firstDeadline(.sentence), review.page?.firstDeadline(.flashcard),
         routineDue].compactMap { $0 }.min()
    }

    @ViewBuilder private func reviewDestination(_ route: ReviewRoute) -> some View {
        switch route {
        case .transfer:
            ReviewTransferScreen(store: store, english: english, starterIDs: review.starterIDs,
                                 onChanged: { review.refresh() }, onCriticalChange: { transferActive = $0 })
                #if DEBUG && targetEnvironment(simulator)
                .safeAreaInset(edge: .bottom) {
                    if SimulatorReviewReminder.canTap {
                        Button(reminders.pendingReview ? "Reminder pending" : "Simulate reminder tap") {
                            reminders.receiveReviewTap()
                        }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier(reminders.pendingReview ? "review.fixture.pending" : "review.fixture.tap")
                    }
                }
                #endif
        case .origin(let origin):
            ReviewOriginScreen(origin: origin, english: english, review: review,
                               store: learningStore, session: ai, makeAudio: { card in
                                   LearningAudio(card: card, device: DeviceAudio(content: root("Lesson")))
                               })
        }
    }

    private func openScheduledReview() {
        // An idle backup screen may still be on the tab's navigation stack.
        // The gate below protects an active Files dialog, preview or edit.
        reviewPath = []
        if reminders.preference.dueOnly, let due = nextReviewDate, due <= Date() {
            if due == routineDue && libraryPath.isEmpty {
                selected = .library
                libraryPath.append(LibraryRoute.routine)
                return
            }
            review.openScheduled(sentences: review.page?.firstDeadline(.sentence) == due)
        }
        selected = .review
    }

    private var safeToOpenReview: Bool {
        guard learningShelf.didLoadCatalog, review.page != nil || review.issue != nil,
              !settings, !assistant, practiceSheet == nil, !transferActive, !reviewEditing, !review.saving,
              model.mode == .idle, !advancedBusy else { return false }
        if selected == .review, case .origin? = reviewPath.last { return false }
        // Child lessons may be recording. Defer navigation until they leave
        // their nested screen; never switch away from a document picker.
        return selected != .library || libraryPath.isEmpty
    }

    private var assistantContext: StudioGuide.Context {
        switch selected {
        case .today:
            let step: StudioGuide.Context.Step
            switch model.practice?.step {
            case .listen: step = .listening
            case .speak: step = model.mode == .recording ? .recording : .readyToSpeak
            case .replay, .compare: step = .reviewing
            case .complete, nil: step = .ready
            }
            return StudioGuide.Context(page: .today, step: step)
        case .library: return StudioGuide.Context(page: .library)
        case .review: return StudioGuide.Context(page: .review)
        case .progress: return StudioGuide.Context(page: .progress)
        case .advanced: return StudioGuide.Context(page: .advanced)
        }
    }

    // Logo and utility controls follow the site's actual breakpoints. The labeled guide
    // remains outside any overflow region; never squeeze away its 44pt target.
    private func masthead(for tab: Tab) -> some View {
        VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) {
                brandRow(tab: tab, wordmark: true, settingsText: true)
                brandRow(tab: tab, wordmark: false, settingsText: true)
                brandRow(tab: tab, wordmark: false, settingsText: false)
                if tab == .today && !shortLandscape {
                    // The guide is pinned in the Today section rail below this row.
                    ScrollView(.horizontal) { brandRow(tab: tab, wordmark: false, settingsText: false) }
                        .scrollIndicators(.visible)
                } else if shortLandscape {
                    // Leave enough vertical room for the lesson with AX text and a landscape keyboard.
                    HStack(spacing: 6) {
                        ScrollView(.horizontal) {
                            brandRow(tab: tab, wordmark: false, settingsText: false, includeGuide: false)
                        }
                        .scrollIndicators(.visible)
                        assistantButton.layoutPriority(1)
                    }
                } else {
                    // Portrait at the largest sizes: stack controls instead of hiding the guide
                    // off the right edge. Language and settings remain directly accessible.
                    VStack(alignment: .trailing, spacing: 2) {
                        brandRow(tab: tab, wordmark: false, settingsText: false, includeGuide: false)
                        assistantButton
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, verticalSizeClass == .compact ? 1 : 3)
            if tab == .today && !shortLandscape {
                divider
                todayContext
            }
            divider
        }
        .background(SpeaklyWeb.canvas)
        .accessibilityElement(children: .contain)
    }

    private var shortLandscape: Bool {
        verticalSizeClass == .compact && dynamicTypeSize.isAccessibilitySize
    }

    private var divider: some View {
        Rectangle().fill(SpeaklyWeb.line).frame(height: 1).accessibilityHidden(true)
    }

    private func brandRow(tab: Tab, wordmark: Bool, settingsText: Bool, includeGuide: Bool = true) -> some View {
        HStack(spacing: 6) {
            // On Today the mark is deliberately static rather than a no-op button.
            if tab == .today {
                brand(wordmark)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "Speakly"))
            } else {
                Button { selected = .today } label: { brand(wordmark) }
                    .accessibilityLabel(t("Speakly, về Hôm nay", "Speakly, go to Today"))
                    .disabled(!controlsAvailable)
            }
            Spacer(minLength: 0)
            Menu {
                Picker(t("Ngôn ngữ", "Language"), selection: $language) {
                    Text("Tiếng Việt").tag("vi")
                    Text("English").tag("en")
                }
            } label: {
                HStack(spacing: 4) {
                    Text(verbatim: english ? "EN" : "VI")
                    Image(systemName: "chevron.down").imageScale(.small)
                }
                .studyChip()
            }
            .menuIndicator(.hidden)
            .accessibilityLabel(t("Ngôn ngữ", "Language"))
            .accessibilityValue(english ? "English" : "Tiếng Việt")
            .accessibilityIdentifier("shell.locale")
            .disabled(!controlsAvailable)
            Button { settings = true } label: {
                HStack(spacing: 4) {
                    Image(systemName: "gearshape")
                    if settingsText { Text(t("Cài đặt", "Settings")) }
                }
                .studyChip()
            }
            .accessibilityLabel(t("Cài đặt", "Settings"))
            .accessibilityIdentifier("settings.open")
            .disabled(!controlsAvailable)
            if tab == .today && shortLandscape { contextMenu }
            if includeGuide && (tab != .today || shortLandscape) { assistantButton }
        }
        .buttonStyle(.plain)
    }

    private func brand(_ wordmark: Bool) -> some View {
        HStack(spacing: 8) {
            SpeaklyBrandMark().frame(width: 30, height: 30)
            if wordmark {
                Text(verbatim: "Speakly")
                    .font(.headline.weight(.semibold))
                    .tracking(-0.65)
                    .foregroundStyle(SpeaklyWeb.ink)
            }
        }
        .fixedSize()
        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var assistantButton: some View {
        Button { assistant = true } label: {
            Label(t("Trợ lý ảo", "Assistant"), systemImage: "bubble.left.and.bubble.right")
                .labelStyle(.titleAndIcon)
                .studyChip(soft: true)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("assistant.open")
        .disabled(!controlsAvailable)
    }

    private var todayContext: some View {
        ViewThatFits(in: .horizontal) {
            contextRow
            HStack(spacing: 6) {
                contextMenu
                Spacer(minLength: 0)
                assistantButton
            }
            HStack(spacing: 6) {
                ScrollView(.horizontal) { contextMenu }.scrollIndicators(.visible)
                assistantButton.layoutPriority(1)
            }
        }
        .padding(.horizontal, 6)
    }

    private var contextMenu: some View {
        Menu {
            Button(t("Hội thoại", "Conversation")) { openPractice(.lesson(.conversation)) }
            Button(t("Phỏng vấn", "Interview")) { openPractice(.lesson(.interview)) }
        } label: {
            HStack(spacing: 4) {
                Text(t("Luyện nói", "Speaking"))
                Image(systemName: "chevron.down").imageScale(.small)
            }
            .studyChip()
        }
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .accessibilityIdentifier("shell.today.sections")
        .disabled(!controlsAvailable)
    }

    private var contextRow: some View {
        HStack(spacing: dynamicTypeSize.isAccessibilitySize ? 10 : 6) {
            Spacer(minLength: 0)
            Text(t("Luyện nói", "Speaking"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SpeaklyWeb.accent)
                .frame(minWidth: 44, minHeight: 44)
                .fixedSize()
                .overlay(alignment: .bottom) {
                    Rectangle().fill(SpeaklyWeb.accent).frame(height: 2).accessibilityHidden(true)
                }
                .accessibilityAddTraits(.isSelected)
            contextLink(t("Hội thoại", "Conversation"), route: .conversation, id: "shell.conversation")
            contextLink(t("Phỏng vấn", "Interview"), route: .interview, id: "shell.interview")
            Spacer(minLength: 0)
            assistantButton
        }
    }

    private func contextLink(_ name: String, route: LibraryRoute, id: String) -> some View {
        Button { openPractice(.lesson(route)) } label: {
            Text(name)
                .font(.subheadline)
                .foregroundStyle(SpeaklyWeb.muted)
                .fixedSize()
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
        .disabled(!controlsAvailable)
    }

    private func openPractice(_ sheet: PracticeSheet) {
        guard selected == .today, controlsAvailable, practiceSheet == nil, !assistant, !settings else { return }
        if sheet == .saved, reviewPath.isEmpty {
            review.openScheduled(sentences: true)
            selected = .review
        } else {
            // A shortcut must never pop another tab's open lesson, export preview or search result.
            // The sheet has its own stack. Opening it performs no network or provider operation.
            practiceSheet = sheet
        }
    }

    private func openProgressTopic(_ id: String) {
        guard selected == .progress, controlsAvailable, !settings, !assistant, practiceSheet == nil,
              let deck = learningShelf.catalog?.decks.first(where: { candidate in
                  candidate.kind == .topic && candidate.cards.contains { $0.webSentenceID == id }
              }), let lesson = deck.speakingLesson,
              let index = lesson.lines.firstIndex(where: { $0.webSentenceID == id }),
              model.openLesson(lesson, index: index) else { return }
        selected = .today
    }

    private func openShortcut(_ entry: PracticeShortcut) {
        switch entry {
        case .pronunciation: openPractice(.lesson(.ipa))
        case .words: openPractice(.lesson(.words))
        case .rhythm: openPractice(.lesson(.rhythm))
        case .studio: openPractice(.lesson(.studio))
        case .topics: openPractice(.topics)
        case .youtube: openPractice(.lesson(.youtube))
        case .saved: openPractice(.saved)
        }
    }

    @ViewBuilder private func shortcutSheet(_ sheet: PracticeSheet) -> some View {
        switch sheet {
        case .lesson(let route):
            NavigationStack {
                destination(route)
                    .toolbar { shortcutDone }
            }
        case .topics:
            NavigationStack {
                TodayTopicPicker(shelf: learningShelf, current: model.practice?.lesson.id, english: english,
                                 onSelect: chooseTodayTopic)
                    .toolbar { shortcutDone }
            }
        case .saved:
            NavigationStack(path: $shortcutReviewPath) {
                ReviewScreen(model: review, english: english, makeAudio: {
                    DevicePronunciationAudio(root: root("Pronunciation"))
                }, openOrigin: { shortcutReviewPath.append(.origin($0)) },
                   onEditing: { reviewEditing = $0 }, showSavedSentences: true)
                .navigationDestination(for: ReviewRoute.self) { route in reviewDestination(route) }
                .toolbar { shortcutDone }
            }
        }
    }

    @ToolbarContentBuilder private var shortcutDone: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button(t("Xong", "Done")) { practiceSheet = nil }
                .accessibilityIdentifier("practice.shortcut.close")
                .disabled(transferActive || reviewEditing)
        }
    }

    private func chooseTodayTopic(_ lesson: Lesson) {
        guard selected == .today, practiceSheet == .topics, model.mode == .idle else { return }
        if model.practice?.lesson.id != lesson.id {
            let practiced = Set(review.page?.stats.done ?? [])
            let index = lesson.lines.firstIndex { line in
                line.webSentenceID.map { !practiced.contains($0) } ?? true
            } ?? 0
            guard model.openLesson(lesson, index: index) else { return }
        }
        practiceSheet = nil
    }

    private var currentSentence: String? { model.practice?.current.webSentenceID }

    private var today: some View {
        PracticeScreen(model: model, english: english, session: ai,
                       isBookmarked: currentSentence.map { review.savedIDs.contains($0) } ?? false,
                       canBookmark: currentSentence != nil && review.page != nil && !review.saving && model.mode == .idle,
                       onToggleBookmark: {
                           if let id = currentSentence, review.page != nil, !review.saving, model.mode == .idle {
                               review.change(.toggle(id))
                           }
                       }, onShortcut: openShortcut)
            .navigationTitle("Speakly")
            #if DEBUG && targetEnvironment(simulator)
            .onChange(of: model.practice?.index, initial: true) { _, index in
                if index != nil { SimulatorSmoke.ready() }
            }
            #endif
            .onChange(of: model.recordedCount) { _, _ in
                if let promptID = model.lastRecordedPromptID,
                   let id = LearningCard.webSentenceID(for: promptID) {
                    review.change(.practice(id, SpeakingStats.localDay(Date())))
                }
            }
            .safeAreaInset(edge: .top) {
                if review.issue != nil {
                    Button(t("Chưa lưu được tiến độ. Tải lại", "Progress unavailable. Reload")) {
                        review.refresh()
                    }
                    .font(.footnote)
                }
            }
    }

    private var library: some View {
        SpeaklyLibraryHome(english: english, studio: LibraryRoute.studio, lessons: .lessons, reading: .reading,
                           interview: .interview, sounds: .sounds, media: .media, documents: .documents,
                           track: .track, online: .online, youtube: .youtube,
                           searchCards: review.page?.catalog.rows ?? [], sentenceRoute: { .sentence($0) },
                           vocabularyRoute: { .vocabulary($0) },
                           makeMedia: {
                               DeviceMediaService(content: root("Media"), history: store,
                                                  onHistoryChange: { review.refresh() })
                           })
            .navigationTitle(t("Kho bài", "Library"))
    }

    @ViewBuilder
    private func destination(_ route: LibraryRoute) -> some View {
        switch route {
        case .lessons, .reading, .conversation, .routine, .sentence, .vocabulary:
            LearningLibraryScreen(
                shelf: learningShelf, english: english, savedIDs: review.savedIDs,
                onBookmark: { id in review.change(.toggle(id)) },
                initialKind: route.learningKind, initialSentence: route.sentenceID, initialDeck: route.vocabularyDeckID)
        case .documents:
            StudyDocumentsScreen(english: english, store: documentsStore,
                                 makeAudio: { card, sample in
                                     StudyDocumentAudio(card: card, sample: sample,
                                                        device: DeviceAudio(content: root("Lesson")))
                                 })
            #if DEBUG && targetEnvironment(simulator)
            .environment(\.studySimulatedPickerURL, lessonFixtures?.selection)
            #endif
        case .interview:
            InterviewScreen(english: english, profiles: InterviewProfiles(store: store),
                            onProfileChange: { review.refresh() }, client: ai,
                            makeAudio: { card in
                                LearningAudio(card: card, device: DeviceAudio(content: root("Lesson")))
                            })
        case .sounds, .ipa, .words, .rhythm:
            let entry: PronunciationEntry? = switch route {
            case .ipa: .ipa
            case .words: .words
            case .rhythm: .rhythm
            default: nil // Library > Pronunciation still opens the full catalog.
            }
            PronunciationScreen(english: english, library: BundlePronunciationLibrary(root: root("Pronunciation")),
                                audio: soundPracticeAudio(), initialSection: entry)
        case .media:
            MediaPracticeScreen(english: english, service: DeviceMediaService(
                content: root("Media"), history: store, onHistoryChange: { review.refresh() }))
        case .track:
            LocalMediaScreen(english: english, service: DeviceLocalMediaService())
        case .online:
            PublicCurriculumScreen(
                english: english,
                source: publicLessonSource,
                store: publicLessonStore,
                makeAudio: { card in LearningAudio(card: card, device: DeviceAudio(content: root("Lesson"))) }
            )
        case .youtube: YouTubeScreen(english: english)
        case .studio:
            StudioRoute(english: english, client: ai, shelf: studio, context: nil,
                        mediaRoot: root("Media"))
        }
    }

    private func soundPracticeAudio() -> any PronunciationAudio {
        #if DEBUG && targetEnvironment(simulator)
        if let fixture = SimulatorPronunciationAudio.make(ProcessInfo.processInfo.arguments) {
            return fixture
        }
        #endif
        return DevicePronunciationAudio(root: root("Pronunciation"))
    }

    private var documentsStore: any StudyDocumentStore {
        #if DEBUG && targetEnvironment(simulator)
        if let simulated = lessonFixtures?.documents { return simulated }
        #endif
        return LocalStudyDocuments(directory: directory)
    }

    private var publicLessonSource: any PublicCurriculumTransport {
        #if DEBUG && targetEnvironment(simulator)
        if let simulated = lessonFixtures?.publicSource { return simulated }
        #endif
        return DevicePublicCurriculum()
    }

    private var publicLessonStore: any LearningStore {
        #if DEBUG && targetEnvironment(simulator)
        if let simulated = lessonFixtures?.publicStore { return simulated }
        #endif
        return LearningFileStore(content: root("Learning"),
                                 directory: directory.appendingPathComponent("PublicLessons"))
    }

}

private extension View {
    func studyTab<T: Hashable>(_ title: String, icon: String, tag: T) -> some View {
        toolbarBackground(SpeaklyWeb.surface, for: .tabBar)
            .toolbarBackground(.visible, for: .tabBar)
            .toolbarBackground(SpeaklyWeb.canvas, for: .navigationBar)
            .tabItem { Label(title, systemImage: icon).symbolVariant(.none) }
            .tag(tag)
    }

    func studyChip(soft: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: soft ? 6 : 4, style: .continuous)
        return font(.footnote.weight(.semibold))
            .foregroundStyle(soft ? SpeaklyWeb.accentDark : SpeaklyWeb.ink)
            .fixedSize(horizontal: true, vertical: true)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .frame(minWidth: 44, minHeight: 44)
            .background(soft ? SpeaklyWeb.accentSoft : SpeaklyWeb.surface, in: shape)
            .overlay {
                shape.strokeBorder(soft ? SpeaklyWeb.accentLine : SpeaklyWeb.lineStrong)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
    }
}
#endif
