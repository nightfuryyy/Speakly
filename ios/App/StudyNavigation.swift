#if !INSTALL_A
import SpeaklyCore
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
    let english: Bool

    private enum Tab { case today, library, review, progress, advanced }
    private enum LibraryRoute: Hashable { case lessons, routine, sounds, media, track, youtube, studio, interview, documents, online }
    #if DEBUG && targetEnvironment(simulator)
    @State private var lessonFixtures = SimulatorLessonFixtures.make()
    #endif
    @State private var assistant = false
    @State private var selected: Tab = .today
    @State private var settings = false
    @State private var libraryPath = NavigationPath()
    @State private var advancedBusy = false
    @State private var diagnostics = SessionDiagnostics()
    @State private var aiEpoch: UInt64 = 0
    @State private var routineDay: String?
    @State private var routineLoaded = false
    @State private var reviewPath: [ReviewRoute] = []
    @State private var transferActive = false
    @State private var reviewEditing = false
    @Environment(\.timeZone) private var timeZone

    private func root(_ name: String) -> URL { Bundle.main.bundleURL.appendingPathComponent(name) }
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    private var tabs: some View {
        TabView(selection: $selected) {
            NavigationStack {
                today
            }
            .tabItem { Label(t("Hôm nay", "Today"), systemImage: "mic") }.tag(Tab.today)
            NavigationStack(path: $libraryPath) {
                library
                    .navigationDestination(for: LibraryRoute.self) { route in destination(route) }
            }
            .tabItem { Label(t("Kho bài", "Library"), systemImage: "books.vertical") }.tag(Tab.library)
            NavigationStack(path: $reviewPath) {
                ReviewScreen(model: review, english: english, makeAudio: {
                    DevicePronunciationAudio(root: root("Pronunciation"))
                }, openOrigin: { reviewPath.append(.origin($0)) },
                   onEditing: { reviewEditing = $0 })
                .navigationDestination(for: ReviewRoute.self) { route in reviewDestination(route) }
                .toolbar { assistantButton; settingsButton }
            }
            .onChange(of: reviewPath) { _, route in
                if route.last != .transfer { transferActive = false }
            }
            .tabItem { Label(t("Ôn tập", "Review"), systemImage: "square.stack") }.tag(Tab.review)
            NavigationStack {
                ReviewProgressScreen(model: review, english: english)
                    .toolbar { assistantButton; settingsButton }
            }
            .tabItem { Label(t("Tiến độ", "Progress"), systemImage: "chart.bar") }.tag(Tab.progress)
            NavigationStack {
                AdvancedPracticeScreen(
                    english: english,
                    audio: DevicePronunciationAudio(root: root("Pronunciation")),
                    shadow: DeviceAdvancedShadow(),
                    onBusy: { advancedBusy = $0 }
                )
                .toolbar { assistantButton; settingsButton }
            }
            .tabItem { Label(t("Nâng cao", "Advanced"), systemImage: "trophy") }.tag(Tab.advanced)
        }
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
                        }
                    }
            }
        }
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
            guard !routineLoaded else { return }
            let source = LearningFileStore(content: root("Learning"), directory: directory)
            let day = try? await source.nextRoutineDay()
            if !routineLoaded { routineDay = day; routineLoaded = true }
        }
        .onChange(of: nextReviewDate, initial: true) { _, next in
            reminders.updateDeadline(next, english: english)
        }
        .reviewReminderLifecycle(model: reminders, english: english, canOpenReview: safeToOpenReview) {
            openScheduledReview()
        }
    }

    private var routineDue: Date? {
        routineDay.flatMap { LearningProgress.startOfDay($0, timeZone: timeZone) }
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
                               store: LearningFileStore(content: root("Learning"), directory: directory),
                               session: ai, makeAudio: { card in
                                   LearningAudio(card: card, device: DeviceAudio(content: root("Lesson")))
                               })
        }
    }

    private var routineIsNext: Bool {
        guard reminders.preference.dueOnly, let due = routineDue else { return false }
        return due == nextReviewDate && due <= Date()
    }

    private func openScheduledReview() {
        // An idle backup screen may still be on the tab's navigation stack.
        // The gate below protects an active Files dialog, preview or edit.
        reviewPath = []
        if reminders.preference.dueOnly, let due = nextReviewDate, due <= Date() {
            if routineIsNext {
                selected = .library
                libraryPath.append(LibraryRoute.routine)
                return
            }
            review.openScheduled(sentences: review.page?.firstDeadline(.sentence) == due)
        }
        selected = .review
    }

    private var safeToOpenReview: Bool {
        guard routineLoaded, review.page != nil || review.issue != nil,
              !settings, !assistant, !transferActive, !reviewEditing, !review.saving,
              model.mode == .idle, !advancedBusy else { return false }
        if selected == .review, case .origin? = reviewPath.last { return false }
        // Child lessons may be recording. Defer navigation until they leave
        // their nested screen; never switch away from a document picker.
        // A retained Library path on another tab also blocks a routine reminder.
        return libraryPath.isEmpty || (selected != .library && !routineIsNext)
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

    private var assistantButton: some View {
        Button(t("Trợ lý ảo", "Assistant")) { assistant = true }
            .accessibilityIdentifier("assistant.open")
            .disabled(model.mode != .idle || advancedBusy)
    }

    private var settingsButton: some View {
        Button { settings = true } label: {
            Label(t("Cài đặt", "Settings"), systemImage: "gearshape")
        }
        .accessibilityIdentifier("settings.open")
        .disabled(model.mode != .idle || advancedBusy)
    }

    private var today: some View {
        PracticeScreen(model: model, english: english, session: ai)
            .navigationTitle("Speakly")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if let position = model.practice?.index {
                        let id = "0-\(position)"
                        let saved = review.savedIDs.contains(id)
                        Button {
                            review.change(.toggle(id))
                        } label: {
                            Label(saved ? t("Bỏ lưu", "Remove bookmark") : t("Lưu câu", "Bookmark"),
                                  systemImage: saved ? "bookmark.fill" : "bookmark")
                        }
                        .disabled(review.page == nil || review.saving || model.mode != .idle)
                        .accessibilityIdentifier("sentence.save")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) { assistantButton; settingsButton }
            }
            #if DEBUG && targetEnvironment(simulator)
            .onChange(of: model.practice?.index, initial: true) { _, index in
                if index != nil { SimulatorSmoke.ready() }
            }
            #endif
            .onChange(of: model.recordedCount) { _, _ in
                if let position = model.practice?.index {
                    review.change(.practice("0-\(position)", SpeakingStats.localDay(Date())))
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
        List {
            NavigationLink(value: LibraryRoute.studio) {
                shelf("Tạo bài luyện với AI", "Create an AI exercise", "sparkles",
                      "Chọn dạng bài, chủ đề và số lượng. Xem lại trước khi lưu.",
                      "Choose a format, topic and size, then review before saving.")
            }
            .accessibilityIdentifier("library.studio")
            NavigationLink(value: LibraryRoute.lessons) {
                shelf("Luyện nói và nghe", "Speaking and listening", "bubble.left.and.bubble.right",
                      "Chủ đề, hội thoại, luyện đọc, từ vựng và Buổi 5 phút.",
                      "Topics, roleplay, reading, vocabulary and five-minute practice.")
            }
            .accessibilityIdentifier("library.lessons")
            NavigationLink(value: LibraryRoute.interview) {
                shelf("Phỏng vấn", "Interview", "person.2",
                      "Chọn nhóm câu hỏi, tập trả lời và xem ví dụ.",
                      "Choose a set, practise your answers and review examples.")
            }
            .accessibilityIdentifier("library.interview")
            NavigationLink(value: LibraryRoute.sounds) {
                shelf("Phát âm", "Pronunciation", "waveform",
                      "IPA, từ dễ nhầm, nhịp câu, trọng âm, âm cuối và nối âm.",
                      "IPA, tricky words, sentence rhythm, stress, endings and linking.")
            }
            .accessibilityIdentifier("library.pronunciation")
            NavigationLink(value: LibraryRoute.media) {
                shelf("Nghe chép, phim và bài hát", "Dictation, films and songs", "headphones",
                      "Nghe bằng giọng máy, luyện theo từng câu và khám phá nguồn xem.",
                      "Use device speech, practise line by line and explore video resources.")
            }
            .accessibilityIdentifier("library.media")
            NavigationLink(value: LibraryRoute.documents) {
                shelf("Tài liệu của tôi", "My documents", "doc.text",
                      "Xem trước và nhập bài nói, bài đọc tương thích từ Tệp.",
                      "Preview and import compatible speaking and reading lessons from Files.")
            }
            .accessibilityIdentifier("library.documents")
            NavigationLink(value: LibraryRoute.track) {
                shelf("Tệp nghe và phụ đề", "Audio and subtitles", "document.badge.plus",
                      "Chọn tệp trên máy và phụ đề SRT hoặc VTT. Không tải lên mạng.",
                      "Choose a local file and SRT or VTT captions. No upload.")
            }
            .accessibilityIdentifier("library.localTrack")
            NavigationLink(value: LibraryRoute.online) {
                shelf("Bài học công khai", "Public lessons", "globe",
                      "Tải theo nhóm khi có mạng. Không thay thế kho có sẵn.",
                      "Load a category when online. Your offline library stays in place.")
            }
            .accessibilityIdentifier("library.public")
            NavigationLink(value: LibraryRoute.youtube) {
                shelf("Xem YouTube", "Watch YouTube", "play.rectangle",
                      "Dán liên kết để mở video. Chỉ kết nối khi bạn chọn phát.",
                      "Paste a link. Only connect when you choose to open it.")
            }
            .accessibilityIdentifier("library.youtube")
        }
        .navigationTitle(t("Kho bài", "Library"))
        .toolbar { assistantButton; settingsButton }
    }

    @ViewBuilder
    private func destination(_ route: LibraryRoute) -> some View {
        switch route {
        case .lessons, .routine:
            LearningLibraryScreen(
                store: LearningFileStore(content: root("Learning"), directory: directory),
                english: english, savedIDs: review.savedIDs,
                onBookmark: { id in review.change(.toggle(id)) },
                initialKind: route == .routine ? .routine : .topic,
                routineChanged: { day in routineDay = day; routineLoaded = true },
                onPractice: { id in review.change(.practice(id, SpeakingStats.localDay(Date()))) },
                session: ai,
                makeAudio: { card in learningPracticeAudio(card) })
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
        case .sounds:
            PronunciationScreen(english: english, library: BundlePronunciationLibrary(root: root("Pronunciation")),
                                audio: soundPracticeAudio())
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

    private func learningPracticeAudio(_ card: LearningCard) -> any PracticeAudio {
        #if DEBUG && targetEnvironment(simulator)
        // Run the real lesson state machine and disk store. Only the audio
        // is simulated in this isolated run. Never request mic permission.
        if SimulatorReviewReminder.isolated,
           ProcessInfo.processInfo.arguments.contains("-exerciseRoutineAudio") {
            return TestAudio()
        }
        #endif
        return LearningAudio(card: card, device: DeviceAudio(content: root("Lesson")))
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

    private func shelf(_ vi: String, _ en: String, _ image: String,
                       _ detailVI: String, _ detailEN: String) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 6) {
                Text(t(vi, en)).font(.headline)
                Text(t(detailVI, detailEN)).font(.subheadline).foregroundStyle(.secondary)
            }.padding(.vertical, 8)
        } icon: {
            Image(systemName: image).foregroundStyle(.tint)
        }
    }
}
#endif
