#if !INSTALL_A
import SpeaklyCore
import SpeaklyDesign
import SpeaklyFeatures
import SpeaklyServices
import SwiftUI
import UIKit

struct StudyNavigation: View {
    let model: PracticeModel
    let review: ReviewModel
    let reminders: ReviewReminderModel
    let store: ReviewSnapshotStore
    let directory: URL
    let ai: any AIClient
    /// Personal Gemini captions for YouTube; nil for clients without that route (simulator fakes).
    private var captionAI: YouTubeAICaptionsPanel.Client? { ai as? YouTubeAICaptionsPanel.Client }
    let studio: any StudioShelf
    let learningStore: LearningFileStore
    let learningShelf: LearningShelf
    let loadBundledSearchRows: @Sendable () async throws -> [ReviewCard]
    let english: Bool
    // Optional read-only source overlay. No network request on first render or as a fallback.
    @State private var publicCurriculum: PublicSourceSelection = {
        #if DEBUG && targetEnvironment(simulator)
        if SimulatorReviewReminder.isolated { return PublicSourceSelection() }
        #endif
        return PublicSourceSelection(preferences: DevicePublicSourcePreference())
    }()

    private enum Tab: Int, CaseIterable { case today, library, review, progress }
    private nonisolated enum LibraryRoute: Hashable {
        case lessons, reading, conversation, routine, sounds, media, track, youtube, studio, interview, documents, online
        case advanced, ipa, words, rhythm, dictationDue, routineDue
        case sentence(String), vocabulary(String), savedMedia(MediaShelfPosition)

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
            case .routine, .routineDue: .routine
            case .conversation: .reply
            case .vocabulary: .vocabulary
            default: .topic
            }
        }
    }

    private nonisolated enum PracticeSheet: Hashable, Identifiable {
        case lesson(LibraryRoute), saved, topics
        var id: Self { self }
    }

    private nonisolated enum AssistantHandoff: Identifiable {
        case draft(StudioDraft), settings

        var id: Int {
            switch self {
            case .draft: 0
            case .settings: 1
            }
        }
    }

    #if DEBUG && targetEnvironment(simulator)
    @State private var lessonFixtures = SimulatorLessonFixtures.make()
    #endif
    @State private var assistant = false
    @State private var locateAfterAssistant = false
    /// A question typed before "Show me the sample" is waiting when the assistant opens again.
    @State private var assistantDraft = ""
    @State private var assistantHandoff: AssistantHandoff?
    @State private var sampleGuideToken = 0
    private struct DictationRevision: Equatable { let bundled: UUID?; let saved: UInt64 }
    @State private var savedMediaRevision: UInt64 = 0
    @State private var dictationRetryCount: Int?
    @State private var mediaCatalogForDue: MediaLibrary?
    @State private var selected: Tab = .today
    @State private var settings = false
    @State private var practiceSheet: PracticeSheet?
    @State private var sheetExit = StudyExitGuard()
    @State private var confirmSheetExit = false
    @State private var libraryPath = NavigationPath()
    @State private var bundledSearchRows: [ReviewCard] = []
    @State private var advancedBusy = false
    @State private var viewingAdvanced = false
    @State private var diagnostics = SessionDiagnostics()
    /// One dictation owner for the assistant and spoken flashcard answers, kept across re-renders.
    @State private var dictation = DeviceSpeechDictation()
    @State private var aiEpoch: UInt64 = 0
    @State private var reviewPath: [ReviewRoute] = []
    @State private var savedRecoveryPath: [ReviewRoute] = []
    @State private var transferActive = false
    @State private var reviewEditing = false
    @Environment(\.timeZone) private var timeZone
    @Environment(\.scenePhase) private var shortcutPhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private let shortcuts = StudyShortcutInbox.shared

    private func root(_ name: String) -> URL { Bundle.main.bundleURL.appendingPathComponent(name) }
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    private var controlsAvailable: Bool {
        model.mode == .idle && !advancedBusy && !reviewEditing && !transferActive && !review.saving
    }

    // Keep each root at an opaque type boundary. This preserves the native tab bar
    // and keeps Xcode from having to infer every callback and modifier in one builder.
    private var tabs: some View {
        TabView(selection: $selected) {
            todayTab
            libraryTab
            reviewTab
            progressTab
        }
        .tint(SpeaklyWeb.accent)
    }

    private var todayTab: some View {
        NavigationStack { today.studyRoot { brandItem; utilityItems } }
            .studyTab(t("Hôm nay", "Today"), icon: "mic", tag: Tab.today)
    }

    private var libraryTab: some View {
        NavigationStack(path: $libraryPath) {
            library
                .studyRoot { brandItem; utilityItems }
                .navigationDestination(for: LibraryRoute.self) { (route: LibraryRoute) in destination(route) }
        }
        .studyTab(t("Kho bài", "Library"), icon: "books.vertical", tag: Tab.library)
    }

    private var reviewTab: some View {
        NavigationStack(path: $reviewPath) {
            reviewHome
                .studyRoot { brandItem; utilityItems }
                .navigationDestination(for: ReviewRoute.self) { (route: ReviewRoute) in reviewDestination(route) }
        }
        .onChange(of: reviewPath) { _, route in
            if route.last != .transfer { transferActive = false }
        }
        .studyTab(t("Ôn tập", "Review"), icon: "square.stack.3d.up", tag: Tab.review)
    }

    private var progressTab: some View {
        NavigationStack {
            ReviewProgressScreen(model: review, english: english, openTopic: progressTopicAction)
                .studyRoot { brandItem; utilityItems }
        }
        .studyTab(t("Tiến độ", "Progress"), icon: "chart.bar.xaxis", tag: Tab.progress)
    }

    private var reviewHome: ReviewScreen {
        ReviewScreen(model: review, english: english, makeAudio: {
            DevicePronunciationAudio(root: root("Pronunciation"))
        }, openOrigin: { reviewPath.append(.origin($0)) }, openMediaOrigin: { reviewPath.append(.mediaOrigin($0)) },
           onEditing: { reviewEditing = $0 },
           onOpenPractice: { openTodayFromReview() },
           onOpenRoutine: { openRoutineFromReview() },
           routineDue: routineDue.map { $0 <= Date() } ?? false,
           dictationRetryCount: dictationRetryCount ?? 0, onOpenDictation: { openDictationDue() },
           dictation: dictation)
    }

    private var progressTopicAction: ((String) -> Void)? {
        guard learningShelf.catalog != nil, model.practice != nil else { return nil }
        return { id in openProgressTopic(id) }
    }

    // MARK: Navigation bar

    /// Identity, not a control: the tab bar already leads to Today.
    @ToolbarContentBuilder private var brandItem: some ToolbarContent {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            // Without this the wordmark sits in a glass capsule and looks tappable.
            ToolbarItem(placement: .topBarLeading) { brand }.sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarLeading) { brand }
        }
        #else
        ToolbarItem(placement: .topBarLeading) { brand }
        #endif
    }

    private var brand: some View {
        HStack(spacing: 8) {
            SpeaklyBrandMark().frame(width: 28, height: 28)
            if !typeSize.isAccessibilitySize {
                Text(verbatim: "Speakly")
                    .font(SpeaklyWeb.wordmarkFont).tracking(-0.65)
                    .foregroundStyle(SpeaklyWeb.ink)
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Speakly"))
    }

    @ToolbarContentBuilder private var utilityItems: some ToolbarContent {
        assistantItem
        ToolbarItem(placement: .topBarTrailing) {
            Button {
                dictation.stop()
                settings = true
            } label: {
                Image(systemName: "gearshape").foregroundStyle(SpeaklyWeb.ink)
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(t("Cài đặt", "Settings"))
            .accessibilityIdentifier("settings.open")
            .disabled(!controlsAvailable)
        }
    }

    /// Same place on every tab, always with its name.
    private var assistantItem: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            Button(action: openAssistant) {
                HStack(spacing: 4) {
                    SpeaklyGuideMark().frame(width: 16, height: 16).accessibilityHidden(true)
                    Text(t("Trợ lý ảo", "Assistant")).font(SpeaklyWeb.guideLabel)
                }
                .foregroundStyle(SpeaklyWeb.accentDark)
                .padding(.horizontal, 4).frame(minHeight: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(t("Trợ lý ảo", "Assistant"))
            .accessibilityIdentifier("assistant.open")
            .disabled(!controlsAvailable)
        }
    }

    private var presentedViewport: some View {
        tabs
            .sheet(isPresented: $assistant, onDismiss: assistantDismissed) { assistantSheet }
            .sheet(isPresented: $settings) { settingsSheet }
            .sheet(item: $practiceSheet, onDismiss: resetSheetExit) { (sheet: PracticeSheet) in shortcutSheet(sheet) }
    }

    private var assistantSheet: some View {
        NativeAssistantScreen(english: english, client: ai, context: assistantContext, openDraft: { draft in
            assistantHandoff = .draft(draft)
        }, openSettings: { assistantHandoff = .settings },
           onClose: { assistant = false }, onLocateSample: assistantSampleAction, draft: $assistantDraft, dictation: dictation)
        // Presented from the assistant, so closing a draft returns to the same conversation.
        .sheet(item: $assistantHandoff, onDismiss: { aiEpoch &+= 1; resetSheetExit() }) { (handoff: AssistantHandoff) in
            assistantHandoffSheet(handoff)
        }
    }

    private func assistantDismissed() {
        guard locateAfterAssistant else { return }
        // Scroll and move VoiceOver only once the sheet is out of the way.
        locateAfterAssistant = false
        sampleGuideToken &+= 1
    }

    /// The closed sheet's screens can outlive it briefly; the next sheet starts with a clean guard.
    private func resetSheetExit() {
        sheetExit = StudyExitGuard()
        confirmSheetExit = false
    }

    private var settingsSheet: some View {
        NavigationStack {
            InstallProbe(reminders: reminders, ai: ai, diagnostics: diagnostics)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(t("Xong", "Done")) { settings = false }
                    }
                }
        }
    }

    private func assistantHandoffSheet(_ handoff: AssistantHandoff) -> some View {
        NavigationStack {
            assistantDestination(handoff)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button {
                            if sheetExit.hasUnsavedWork { confirmSheetExit = true } else { assistantHandoff = nil }
                        } label: {
                            Label(t("Về Trợ lý ảo", "Back to Assistant"), systemImage: "chevron.backward")
                        }
                        .accessibilityIdentifier("assistant.return")
                    }
                }
        }
        .modifier(SheetExitPrompt(exit: sheetExit, english: english, asking: $confirmSheetExit) { assistantHandoff = nil })
    }

    var body: some View {
        presentedViewport
        .modifier(ManagedInviteFlow(ai: ai, english: english) { aiEpoch &+= 1 })
        .environment(review)
        .environment(\.studyTools, StudyTools(live: { player, prompt, english in
            AnyView(ConversationLauncher(prompt: prompt, english: english, ai: ai, player: player) { aiEpoch &+= 1 })
        }, score: { player, text, english in
            AnyView(PhoneScoreLauncher(player: player, text: text, english: english))
        }))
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
        .onReceive(NotificationCenter.default.publisher(for: SupportLog.didChange).receive(on: RunLoop.main)) { _ in
            diagnostics.refresh()
        }
        .task {
            if review.page == nil { review.refresh() }
            await learningShelf.load()
        }
        .onReceive(NotificationCenter.default.publisher(for: MediaShelf.didChange).receive(on: RunLoop.main)) { _ in
            savedMediaRevision &+= 1
        }
        .task(id: DictationRevision(bundled: review.page?.revision, saved: savedMediaRevision)) {
            // Same bank and exact validated retry keys used by the dictation screen;
            // an arbitrary imported row is not an actionable reminder.
            var bundled: Int?
            do {
                let media: MediaLibrary
                if let cached = mediaCatalogForDue { media = cached }
                else {
                    media = try await DeviceMediaService(content: root("Media")).load()
                    try Task.checkCancellation()
                    mediaCatalogForDue = media
                }
                let history = try await store.dictationHistory(library: media)
                try Task.checkCancellation()
                bundled = history.retries.count
            } catch { if Task.isCancelled { return } }
            let privateRetries = try? await MediaShelf.shared.retryCount()
            guard !Task.isCancelled else { return }
            if bundled == nil && privateRetries == nil { dictationRetryCount = nil }
            else { dictationRetryCount = (bundled ?? 0) + (privateRetries ?? 0) }
        }
        .task {
            guard bundledSearchRows.isEmpty, let rows = try? await loadBundledSearchRows(),
                  !Task.isCancelled else { return }
            bundledSearchRows = rows
        }
        .onChange(of: nextReviewDate, initial: true) { _, next in
            reminders.updateDeadline(next, english: english)
        }
        .reviewReminderLifecycle(model: reminders, english: english, canOpenReview: safeToOpenReview) {
            openScheduledReview()
        }
        .onChange(of: shortcuts.pending != nil && shortcutPhase == .active && safeToOpenReview, initial: true) { _, ready in
            guard ready, let shortcut = shortcuts.consume() else { return }
            openShortcut(shortcut)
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
                                 onChanged: {
                                     review.refresh()
                                     Task { await learningShelf.reloadAfterTransfer() }
                                 }, onCriticalChange: { transferActive = $0 })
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
        case .mediaOrigin(let mediaOrigin):
            switch mediaOrigin {
            case .film(let cue):
                MediaPracticeScreen(english: english, service: DeviceMediaService(content: root("Media"), history: store,
                                    onHistoryChange: { review.refresh() }), review: review, initialFilmCueID: cue,
                                    savedRetryDestination: { AnyView(savedMediaDestination($0)) })
            case .saved(let position): savedMediaDestination(position)
            }
        case .origin(let origin):
            ReviewOriginScreen(origin: origin, english: english, review: review,
                               store: learningStore, session: ai, makeAudio: { card in
                                   LearningAudio(card: card, device: DeviceAudio(content: root("Lesson")),
                                                 online: ai as? any SampleVoiceClient)
                               })
        }
    }

    private func openScheduledReview() {
        // An idle backup screen may still be on the tab's navigation stack.
        // The gate below protects an active Files dialog, preview or edit.
        if reminders.preference.dueOnly, let due = nextReviewDate, due <= Date(), due == routineDue {
            openRoutine(preferDue: true)
            return
        }
        guard leaveReviewDetail() else { return }
        if reminders.preference.dueOnly, let due = nextReviewDate, due <= Date() {
            review.openScheduled(sentences: review.page?.firstDeadline(.sentence) == due)
        }
        selected = .review
    }

    private var safeToOpenReview: Bool {
        guard learningShelf.didLoadCatalog, review.page != nil || review.issue != nil,
              !settings, !assistant, assistantHandoff == nil, practiceSheet == nil,
              !transferActive, !reviewEditing, !review.saving,
              model.mode == .idle, !advancedBusy else { return false }
        if selected == .review {
            switch reviewPath.last {
            case .origin?, .mediaOrigin?: return false
            default: break
            }
        }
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
        case .library: return StudioGuide.Context(page: viewingAdvanced ? .advanced : .library)
        case .review: return StudioGuide.Context(page: .review)
        case .progress: return StudioGuide.Context(page: .progress)
        }
    }

    // MARK: Today's bar

    /// Conversation and Interview stay one tap away. What is waiting for review shares their row.
    private func todayBar(_ page: ReviewPage?) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                practiceChips
                Spacer(minLength: 0)
                if let page { resume(page) }
            }
            if verticalSizeClass != .compact {
                VStack(alignment: .leading, spacing: 0) {
                    practiceChips
                    if let page { resume(page) }
                }
            }
            // Largest text sizes: one scrolling row, so the bar never covers a landscape screen.
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    practiceChips
                    if let page { resume(page) }
                }
            }
            .scrollIndicators(.visible)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var practiceChips: some View {
        // These open their own lesson. They are buttons, not tabs of this page.
        HStack(spacing: 6) {
            practiceChip(t("Hội thoại", "Conversation"), route: .conversation, id: "shell.conversation")
            practiceChip(t("Phỏng vấn", "Interview"), route: .interview, id: "shell.interview")
        }
    }

    private func practiceChip(_ name: String, route: LibraryRoute, id: String) -> some View {
        Button { openPractice(.lesson(route)) } label: { Text(name).studyChip() }
            .buttonStyle(.plain)
            .accessibilityIdentifier(id)
            .disabled(!controlsAvailable)
    }

    private func dismissKeyboard() {
        _ = UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func openAssistant() {
        guard controlsAvailable, !settings, practiceSheet == nil, assistantHandoff == nil else { return }
        dismissKeyboard()
        dictation.stop()  // A spoken flashcard answer must not keep listening behind the sheet.
        locateAfterAssistant = false
        assistant = true
    }

    private var assistantSampleAction: (@MainActor () -> Void)? {
        guard selected == .today, let practice = model.practice, practice.step != .complete else { return nil }
        return { locateAfterAssistant = true; assistant = false }
    }

    @ViewBuilder private func assistantDestination(_ handoff: AssistantHandoff) -> some View {
        switch handoff {
        case .draft(let draft):
            StudioRoute(english: english, client: ai, shelf: studio, context: nil,
                        mediaRoot: root("Media"), initialDraft: draft) { aiEpoch &+= 1 }
        case .settings:
            ManagedAISettingsScreen(english: english, ai: ai)
        }
    }

    private func openTodayFromReview() {
        guard selected == .review, reviewPath.isEmpty, controlsAvailable,
              !settings, !assistant, practiceSheet == nil else { return }
        selected = .today
    }

    /// Siri/Shortcuts entries wait for the same idle gate as a reminder tap.
    private func openShortcut(_ shortcut: StudyShortcut) {
        switch shortcut {
        case .today:
            selected = .today
        case .fiveMinute:
            openRoutine()
        case .review:
            if leaveReviewDetail() { selected = .review }
        }
    }

    /// Back to the review queue, unless a lesson opened from a card is still there with an
    /// answer or a recording. Then only show that tab and let the learner finish.
    private func leaveReviewDetail() -> Bool {
        switch reviewPath.last {
        case .origin?, .mediaOrigin?:
            selected = .review
            return false
        default:
            reviewPath = []
            return true
        }
    }

    private func openRoutineFromReview() {
        guard selected == .review, reviewPath.isEmpty, controlsAvailable,
              !settings, !assistant, practiceSheet == nil else { return }
        openRoutine()
    }

    private func openDictationDue() {
        guard controlsAvailable, !settings, !assistant, practiceSheet == nil else { return }
        practiceSheet = .lesson(.dictationDue)
    }

    private func openRoutine(preferDue: Bool = false) {
        let target: LibraryRoute = preferDue ? .routineDue : .routine
        if libraryPath.isEmpty {
            selected = .library
            libraryPath.append(target)
        } else {
            // A prompt or notification can be followed without discarding an existing Library drill.
            practiceSheet = .lesson(target)
        }
    }

    private func openPractice(_ sheet: PracticeSheet) {
        guard selected == .today, controlsAvailable, practiceSheet == nil, !assistant, !settings else { return }
        // The web's bookmark list is a separate surface from graded Review. All
        // quick entries leave the other tabs' independent navigation history intact.
        if sheet == .saved { savedRecoveryPath = [] }
        practiceSheet = sheet
    }

    private func openProgressTopic(_ id: String) {
        guard selected == .progress, controlsAvailable, !settings, !assistant, practiceSheet == nil,
              jumpToPracticeSentence(id) else { return }
        selected = .today
    }

    private func openSavedSentence(_ id: String) {
        guard practiceSheet == .saved, selected == .today, controlsAvailable, jumpToPracticeSentence(id) else { return }
        practiceSheet = nil
    }

    private func jumpToPracticeSentence(_ id: String) -> Bool {
        guard let deck = learningShelf.catalog?.decks.first(where: { candidate in
                  candidate.kind == .topic && candidate.cards.contains { $0.webSentenceID == id }
              }), let lesson = deck.speakingLesson,
              let index = lesson.lines.firstIndex(where: { $0.webSentenceID == id }) else { return false }
        return model.openLesson(lesson, index: index)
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
        case .fiveMinute:
            guard selected == .today, controlsAvailable, practiceSheet == nil, !assistant, !settings else { return }
            openRoutine()
        case .nextTopic: openNextTopic()
        }
    }

    /// Opens the topic after the current one, at its first sentence not yet practiced.
    /// Falls back to the topic picker until the catalog has loaded.
    private func openNextTopic() {
        guard selected == .today, controlsAvailable, practiceSheet == nil, !assistant, !settings,
              model.mode == .idle else { return }
        guard let all = learningShelf.catalog?.decks.compactMap(\.speakingLesson), !all.isEmpty else {
            openPractice(.topics)
            return
        }
        let current = all.firstIndex { $0.id == model.practice?.lesson.id } ?? -1
        let next = all[(current + 1) % all.count]
        let practiced = Set(review.page?.stats.done ?? [])
        let index = next.lines.firstIndex { line in
            line.webSentenceID.map { !practiced.contains($0) } ?? true
        } ?? 0
        model.openLesson(next, index: index)
    }

    @ViewBuilder private func shortcutSheet(_ sheet: PracticeSheet) -> some View {
        switch sheet {
        case .lesson(let route):
            NavigationStack {
                destination(route)
                    .toolbar { shortcutDone }
            }
            .modifier(SheetExitPrompt(exit: sheetExit, english: english, asking: $confirmSheetExit) { practiceSheet = nil })
        case .topics:
            NavigationStack {
                TodayTopicPicker(shelf: learningShelf, current: model.practice?.lesson.id, english: english,
                                 onSelect: chooseTodayTopic)
                    .toolbar { shortcutDone }
            }
            .modifier(SheetExitPrompt(exit: sheetExit, english: english, asking: $confirmSheetExit) { practiceSheet = nil })
        case .saved:
            NavigationStack(path: $savedRecoveryPath) {
                SavedBookmarksScreen(model: review, english: english, openSentence: openSavedSentence)
                    .navigationDestination(for: ReviewRoute.self) { (route: ReviewRoute) in
                        reviewDestination(route).toolbar(.visible, for: .navigationBar)
                    }
                    .toolbar {
                        if savedRecoveryPath.isEmpty {
                            ToolbarItem(placement: .confirmationAction) {
                                Button(t("Đóng", "Close")) { practiceSheet = nil }
                                    .accessibilityIdentifier("practice.shortcut.close")
                            }
                        }
                    }
            }
            .modifier(SheetExitPrompt(exit: sheetExit, english: english, blocked: transferActive,
                                      asking: $confirmSheetExit) { practiceSheet = nil })
            .onChange(of: savedRecoveryPath) { _, route in
                if route.last != .transfer { transferActive = false }
            }
        }
    }

    @ToolbarContentBuilder private var shortcutDone: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button(t("Xong", "Done")) {
                if sheetExit.hasUnsavedWork { confirmSheetExit = true } else { practiceSheet = nil }
            }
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
                       canBookmark: currentSentence != nil && review.canEdit && model.mode == .idle,
                       onToggleBookmark: {
                           if let id = currentSentence, review.canEdit, model.mode == .idle {
                               review.change(.toggle(id))
                           }
                       }, onShortcut: openShortcut, sampleGuideToken: sampleGuideToken,
                       onlyCompactVoice: { await DeviceVoices.onlyCompact() })
            .navigationTitle("Speakly")
            #if DEBUG && targetEnvironment(simulator)
            .onChange(of: model.practice?.index, initial: true) { _, index in
                if index != nil { SimulatorSmoke.ready() }
            }
            #endif
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    todayBar(review.page.flatMap { $0.recovered ? nil : $0 })
                    if review.page?.recovered == true {
                        Button(t("Bản lưu trước chỉ đọc · Xem câu đã lưu", "Earlier backup is read-only · See saved sentences")) {
                            openPractice(.saved)
                        }
                        .buttonStyle(SpeaklyLinkButtonStyle()).font(.footnote)
                        .accessibilityIdentifier("today.review.recovery")
                        .disabled(!controlsAvailable)
                    } else if review.issue != nil {
                        Button(t("Chưa lưu được tiến độ. Tải lại", "Progress unavailable. Reload")) {
                            review.refresh()
                        }
                        .buttonStyle(SpeaklyLinkButtonStyle()).font(.footnote)
                    }
                }
                .padding(.horizontal, 14)
                .background(SpeaklyWeb.canvas)
                .overlay(alignment: .bottom) { Rectangle().fill(SpeaklyWeb.line).frame(height: 1).accessibilityHidden(true) }
            }
    }

    private struct Waiting: Identifiable {
        let id: String
        let title: String
        let count: Int
        let open: @MainActor () -> Void
    }

    private func waiting(_ page: ReviewPage, now: Date) -> [Waiting] {
        var items: [Waiting] = []
        if learningShelf.hasRoutineInProgress {
            items.append(Waiting(id: "routine", title: t("Tiếp tục buổi 5 phút", "Continue 5-minute practice"), count: 1) { openRoutine() })
        }
        if routineDue.map({ $0 <= now }) ?? false {
            items.append(Waiting(id: "routineDue", title: t("Ôn buổi 5 phút", "Review 5-minute practice"), count: 1) {
                openRoutine(preferDue: true)
            })
        }
        if let retry = dictationRetryCount, retry > 0 {
            items.append(Waiting(id: "dictation", title: t("Ôn lỗi nghe chép", "Review dictation mistakes") + " · \(retry)", count: retry) {
                openDictationDue()
            })
        }
        // A sentence saved a moment ago counts too: it has no date yet but is waiting to be learned.
        let (words, sentences) = page.reviewCounts(now: now)
        if words + sentences > 0 {
            items.append(Waiting(id: "review", title: t("Ôn tập", "Review") + " · \(words + sentences)", count: words + sentences) {
                guard leaveReviewDetail() else { return }
                review.openScheduled(sentences: sentences > 0)
                selected = .review
            })
        }
        return items
    }

    /// One thing waiting opens directly; several open a menu.
    private func resume(_ page: ReviewPage) -> some View {
        TimelineView(.periodic(from: Date(), by: 60)) { context in
            let items = waiting(page, now: context.date)
            Group {
                if items.count == 1, let only = items.first {
                    Button(action: only.open) { resumeLabel(only.title) }
                } else if !items.isEmpty {
                    Menu {
                        ForEach(items) { item in Button(item.title, action: item.open) }
                    } label: {
                        resumeLabel(t("Cần ôn", "To review") + " · \(items.reduce(0) { $0 + $1.count })")
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(!controlsAvailable)
            .accessibilityIdentifier("today.resumeDue")
        }
    }

    private func resumeLabel(_ title: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "arrow.clockwise").imageScale(.small).accessibilityHidden(true)
            Text(title)
        }
        .studyChip(soft: true)
    }

    private var library: some View {
        SpeaklyLibraryHome(english: english, studio: LibraryRoute.studio, lessons: .lessons, reading: .reading,
                           interview: .interview, sounds: .sounds, media: .media, documents: .documents,
                           track: .track, online: .online, youtube: .youtube, advanced: .advanced,
                           searchCards: bundledSearchRows, sentenceRoute: { .sentence($0) },
                           vocabularyRoute: { .vocabulary($0) },
                           savedMediaRoute: { .savedMedia($0) }, navigationPath: $libraryPath,
                           makeMedia: {
                               DeviceMediaService(content: root("Media"), history: store,
                                                  onHistoryChange: { review.refresh() })
                           }, review: review, curriculum: publicCurriculum)
            .navigationTitle(t("Kho bài", "Library"))
    }

    private var documentsDestination: some View {
        StudyDocumentsScreen(english: english, store: documentsStore,
                                 siteLibrary: { AnyView(OwnerLibraryView(english: english)) },
                                 makeAudio: { card, sample in
                                     #if DEBUG && targetEnvironment(simulator)
                                     if SimulatorReviewReminder.isolated, ProcessInfo.processInfo.arguments.contains("-localSpeechFixture") {
                                         // Keep the production document adapter. Only replace its recorder.
                                         return StudyDocumentAudio(card: card, sample: sample, device: TestAudio())
                                     }
                                     #endif
                                     return StudyDocumentAudio(card: card, sample: sample,
                                                               device: DeviceAudio(content: root("Lesson")))
                                 })
            #if DEBUG && targetEnvironment(simulator)
            .environment(\.studySimulatedPickerURL, lessonFixtures?.selection)
            #endif
    }

    @ViewBuilder private func savedMediaDestination(_ position: MediaShelfPosition) -> some View {
        if position.youtube { YouTubeScreen(english: english, initialPosition: position, captionAI: captionAI) }
        else { LocalMediaScreen(english: english, service: DeviceLocalMediaService(), initialPosition: position, review: review) }
    }

    @ViewBuilder
    private func destination(_ route: LibraryRoute) -> some View {
        switch route {
        case .lessons, .reading, .conversation, .routine, .routineDue, .sentence, .vocabulary:
            LearningLibraryScreen(
                shelf: learningShelf, english: english, savedIDs: review.savedIDs,
                onBookmark: { id in review.change(.toggle(id)) },
                initialKind: route.learningKind, initialSentence: route.sentenceID, initialDeck: route.vocabularyDeckID,
                entryTopicID: route == .conversation ? (model.practice?.lesson.id ?? "topic:topic-0") : nil,
                quickEntry: [.conversation, .routine, .routineDue, .reading].contains(route),
                preferDue: route == .routineDue, studioShelf: studio, documents: { AnyView(documentsDestination) }, curriculum: publicCurriculum)
        case .documents: documentsDestination
        case .interview:
            InterviewScreen(english: english, quickEntry: true, profiles: InterviewProfiles(store: store),
                            onProfileChange: { review.refresh() }, client: ai,
                            tracks: publicCurriculum.snapshot(.interview)?.tracks ?? InterviewTrack.bundled,
                            publicTrackIDs: publicCurriculum.snapshot(.interview)?.publicTrackIDs ?? [],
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
                                audio: soundPracticeAudio(), initialSection: entry, publicSource: publicCurriculum)
        case .media, .dictationDue:
            MediaPracticeScreen(english: english, service: DeviceMediaService(
                content: root("Media"), history: store, onHistoryChange: { review.refresh() }), review: review,
                                initialDictationMistakes: route == .dictationDue,
                                savedRetryDestination: { AnyView(savedMediaDestination($0)) },
                                curriculum: route == .media ? publicCurriculum : nil)
        case .savedMedia(let position): savedMediaDestination(position)
        case .track:
            LocalMediaScreen(english: english, service: DeviceLocalMediaService(), review: review)
        case .online:
            PublicCurriculumScreen(
                english: english,
                source: publicLessonSource,
                store: publicLessonStore,
                curriculum: publicCurriculum, makeMedia: { DeviceMediaService(content: root("Media")) },
                makeAudio: { card in LearningAudio(card: card, device: DeviceAudio(content: root("Lesson"))) }
            )
        case .youtube: YouTubeScreen(english: english, captionAI: captionAI)
        case .advanced:
            AdvancedPracticeScreen(english: english, audio: advancedPracticeAudio(),
                                   shadow: DeviceAdvancedShadow(), onBusy: { advancedBusy = $0 })
                .toolbar { assistantItem }
                .onAppear { viewingAdvanced = true }
                .onDisappear { viewingAdvanced = false }
        case .studio:
            StudioRoute(english: english, client: ai, shelf: studio, context: nil,
                        mediaRoot: root("Media")) { aiEpoch &+= 1 }
        }
    }

    private func advancedPracticeAudio() -> any PronunciationAudio {
        #if DEBUG && targetEnvironment(simulator)
        let args = ProcessInfo.processInfo.arguments
        // A deliberate retell fixture fails if the UI opens any other window.
        if args.contains("-exerciseRoutineAudio"),
           let fixture = SimulatorPronunciationAudio.make(args, expectedWindow: .retellFour) {
            return fixture
        }
        #endif
        return DevicePronunciationAudio(root: root("Pronunciation"))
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

    /// A tab's first screen: brand and tools in the navigation bar, the title in the page itself.
    func studyRoot<Items: ToolbarContent>(@ToolbarContentBuilder _ items: () -> Items) -> some View {
        navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(SpeaklyWeb.canvas, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                items()
                // The system title still names the back button; the page shows its own heading.
                ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
            }
    }

    func studyChip(soft: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous)
        return font(SpeaklyWeb.headerLabel)
            .foregroundStyle(soft ? SpeaklyWeb.accentDark : SpeaklyWeb.ink)
            .fixedSize(horizontal: true, vertical: true)
            .padding(.horizontal, 10).frame(minWidth: 44, minHeight: 34)
            .background(soft ? SpeaklyWeb.accentSoft : SpeaklyWeb.surface, in: shape)
            .overlay {
                shape.strokeBorder(soft ? SpeaklyWeb.accentLine : SpeaklyWeb.lineStrong)
                    .allowsHitTesting(false)
            }
            // The chip looks compact; the target stays 44 points.
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}
#endif
