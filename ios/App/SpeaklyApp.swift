import SwiftUI
#if !INSTALL_A
import SpeaklyCore
import SpeaklyFeatures
import SpeaklyServices
import UIKit
import UniformTypeIdentifiers

@MainActor
final class ReminderAppDelegate: NSObject, UIApplicationDelegate {
    let reminders: ReviewReminderModel = {
        #if DEBUG && targetEnvironment(simulator)
        if SimulatorReviewReminder.isolated {
            let inMemory = SimulatorReviewReminder()
            return ReviewReminderModel(store: inMemory, notifications: inMemory)
        }
        #endif
        return ReviewReminderModel(store: DeviceReminderStore(), notifications: DeviceReviewNotifications())
    }()
    private lazy var taps = ReviewReminderDelegate { [weak self] in
        self?.reminders.receiveReviewTap()
    }

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        #if DEBUG && targetEnvironment(simulator)
        if SimulatorReviewReminder.isolated { return true }
        #endif
        taps.install()
        return true
    }
}

/// Opening an invitation never starts a request. Import only the private code,
/// prompt with the exact destinations, and keep the code out of view text.
struct ManagedInviteFlow: ViewModifier {
    static let type = UTType(exportedAs: "com.nightfuryyy.speakly.invite", conformingTo: .data)

    let ai: any AIClient
    let english: Bool
    var picker: Binding<Bool>?
    let renewed: () -> Void
    @Environment(\.scenePhase) private var scene
    @State private var pending: AISecret?
    @State private var task: Task<Void, Never>?
    @State private var notice: String?
    @State private var confirm = false

    func body(content: Content) -> some View {
        let decorated = content
            .alert(t("Kích hoạt AI thử nghiệm?", "Activate beta AI?"), isPresented: $confirm) {
                Button(t("Đủ 18 tuổi · Gemini", "Age 18+ · Gemini")) { activate(allowGroq: false) }
                Button(t("Đủ 18 tuổi · Gemini và Groq", "Age 18+ · Gemini and Groq")) { activate(allowGroq: true) }
                Button(t("Hủy", "Cancel"), role: .cancel) { pending = nil }
            } message: {
                Text(t(
                    "Kích hoạt chỉ gửi mã mời tới máy chủ Speakly (speakly-gemini-probe-sg.onrender.com). Sau đó, chỉ khi bạn bấm gửi, văn bản mới được chuyển tới máy chủ Speakly rồi tới Gemini, hoặc Groq khi cần nếu bạn chọn. Không gửi bản ghi, dữ liệu riêng tư hoặc nhạy cảm. Không cần nhập khóa API.",
                    "Activation sends only the invitation code to Speakly (speakly-gemini-probe-sg.onrender.com). Later, only when you choose to send, text goes to Speakly and then Gemini, with Groq as a possible fallback if you choose it. Do not send recordings or private or sensitive data. No API key is required."
                ))
            }
            .alert(t("AI thử nghiệm Speakly", "Speakly beta AI"), isPresented: Binding(
                get: { notice != nil }, set: { if !$0 { notice = nil } }
            )) {
                Button("OK") { notice = nil }
            } message: {
                Text(notice ?? "")
            }
            .overlay(alignment: .top) {
                if task != nil {
                    ProgressView(t("Đang kích hoạt…", "Activating…"))
                        .padding(10)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.top, 8)
                }
            }
            .onChange(of: scene) { _, phase in
                if phase == .background { stop() }
            }
            .onDisappear { stop() }

        if let picker {
            decorated.fileImporter(isPresented: picker, allowedContentTypes: [Self.type]) {
                if case .success(let url) = $0 { receive(url) }
            }
        } else {
            decorated.onOpenURL { receive($0) }
        }
    }

    private func receive(_ url: URL) {
        guard ai is any ManagedInviteClient, task == nil, url.isFileURL,
              url.pathExtension.lowercased() == "speaklyinvite" else { return }
        do {
            pending = try ManagedInviteFile.read(url)
            confirm = true
        } catch {
            notice = t("Không mở được tệp mời. Hãy chọn tệp .speaklyinvite được gửi riêng cho bạn.",
                       "Couldn't open the invitation. Choose the .speaklyinvite file sent privately to you.")
        }
    }

    private func activate(allowGroq: Bool) {
        guard task == nil, let code = pending, let client = ai as? any ManagedInviteClient else { return }
        pending = nil
        task = Task { @MainActor in
            defer { task = nil }
            let state = await client.snapshot()
            guard !Task.isCancelled else { return }
            do {
                _ = try await client.activateManagedInvite(code, allowGroq: allowGroq, revision: state.revision)
                guard !Task.isCancelled else { return }
                renewed()
                notice = t("Đã kích hoạt. Dùng AI cho văn bản mà không cần khóa API.",
                           "Activated. You can now use text AI without an API key.")
            } catch {
                guard !Task.isCancelled else { return }
                notice = t("Chưa kích hoạt được. Kiểm tra kết nối hoặc xin lại tệp mời nếu tệp đã dùng hay hết hạn.",
                           "Activation failed. Check the connection or ask for a new invitation if yours was used or expired.")
            }
        }
    }

    private func stop() {
        pending = nil
        confirm = false
        notice = nil
        task?.cancel()
    }

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }
}

struct ManagedAISettingsScreen: View {
    let english: Bool
    let ai: any AIClient
    @State private var choosing = false
    @State private var epoch: UInt64 = 0

    var body: some View {
        AISettingsScreen(english: english, session: ai, managedInviteEpoch: epoch, openManagedInvite: {
            choosing = true
        })
        .modifier(ManagedInviteFlow(ai: ai, english: english, picker: $choosing) { epoch &+= 1 })
    }
}
#endif

@main
struct SpeaklyApp: App {
    #if !INSTALL_A
    @UIApplicationDelegateAdaptor(ReminderAppDelegate.self) private var delegate
    @AppStorage("speakly.locale") private var language = "vi"
    @State private var model: PracticeModel
    @State private var review: ReviewModel
    @State private var learningShelf: LearningShelf
    private let learningStore: LearningFileStore
    private let loadBundledSearchRows: @Sendable () async throws -> [ReviewCard]
    private let store: ReviewSnapshotStore
    private let folder: URL
    private let ai: any AIClient
    private let studio: LocalStudioShelf
    @Environment(\.scenePhase) private var phase

    init() {
        let root = Bundle.main.bundleURL.appendingPathComponent("Lesson")
        var directory = URL.applicationSupportDirectory
        let client: any AIClient
        let wordAudio: (any PracticeWordAudio)?
        #if DEBUG && targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        let fixtureAudio: (any PracticeAudio)?
        if arguments.contains("-uiTesting") {
            // Both test clients are isolated from Keychain and URLSession.
            if let fallback = SimulatorRecordingFallback.make(arguments) {
                client = fallback
            } else {
                client = SimulatorStudioAI(arguments: arguments)
            }
            directory = directory.appendingPathComponent("Smoke")
            let args = arguments
            if let slot = args.firstIndex(of: "-fixtureRun"), slot + 1 < args.count,
               let run = UUID(uuidString: args[slot + 1]) {
                directory = directory.appendingPathComponent(run.uuidString)
            }
            SimulatorReviewFiles.installRecoveredBookmarks(in: directory)
            SimulatorReviewFiles.installUnreadableSnapshot(in: directory)
            fixtureAudio = SimulatorRecordingAudio.make(arguments: arguments) ?? TestAudio()
            wordAudio = arguments.contains("-showTodayWords") ? SimulatorTodayWordAudio() : nil
        } else {
            client = PersonalAI()
            fixtureAudio = nil
            wordAudio = TodayDeviceWordAudio(device: DeviceAudio(content: root))
        }
        #else
        client = PersonalAI()
        let fixtureAudio: (any PracticeAudio)? = nil
        wordAudio = TodayDeviceWordAudio(device: DeviceAudio(content: root))
        #endif
        ai = client
        let learning = LearningFileStore(content: Bundle.main.bundleURL.appendingPathComponent("Learning"),
                                         directory: directory)
        learningStore = learning
        let positions = LocalStore(content: root, directory: directory)
        let audio = fixtureAudio ?? TodayPracticeAudio(device: DeviceAudio(content: root), library: learning)
        _model = State(initialValue: PracticeModel(store: TodayTopicRepository(positions: positions, library: learning),
                                                  audio: audio, wordAudio: wordAudio))
        let database = ReviewSnapshotStore(directory: directory)
        store = database
        folder = directory
        studio = LocalStudioShelf(directory: directory)
        let index = Bundle.main.bundleURL.appendingPathComponent("Review/index.json")
        let workspace = LocalReviewWorkspace(catalogURL: index, store: database)
        loadBundledSearchRows = { try await workspace.bundledSearchRows() }
        let reviewModel = ReviewModel(storage: workspace)
        _review = State(initialValue: reviewModel)
        _learningShelf = State(initialValue: LearningShelf(store: learning, onPractice: { id in
            reviewModel.change(.practice(id, SpeakingStats.localDay(Date())))
        }, session: client, makeAudio: { card in
            #if DEBUG && targetEnvironment(simulator)
            if SimulatorReviewReminder.isolated, ProcessInfo.processInfo.arguments.contains("-exerciseRoutineAudio") {
                return TestAudio()
            }
            #endif
            return LearningAudio(card: card, device: DeviceAudio(content: root))
        }))
    }
    #endif

    var body: some Scene {
        WindowGroup {
            #if INSTALL_A
            NavigationStack { InstallProbe() }
            #else
            StudyNavigation(model: model, review: review, reminders: delegate.reminders,
                            store: store, directory: folder, ai: ai, studio: studio,
                            learningStore: learningStore, learningShelf: learningShelf,
                            loadBundledSearchRows: loadBundledSearchRows, english: language == "en")
                .onChange(of: phase) { _, state in
                    if state == .background { Task { await ai.cancel() } }
                }
            #endif
        }
    }
}
