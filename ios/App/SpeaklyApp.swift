import SwiftUI
#if !INSTALL_A
import SpeaklyCore
import SpeaklyFeatures
import SpeaklyServices
import UIKit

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
#endif

@main
struct SpeaklyApp: App {
    #if !INSTALL_A
    @UIApplicationDelegateAdaptor(ReminderAppDelegate.self) private var delegate
    @AppStorage("speakly.locale") private var language = "vi"
    @State private var model: PracticeModel
    @State private var review: ReviewModel
    private let store: ReviewSnapshotStore
    private let folder: URL
    private let ai: any AIClient
    private let studio: LocalStudioShelf
    @Environment(\.scenePhase) private var phase

    init() {
        let root = Bundle.main.bundleURL.appendingPathComponent("Lesson")
        var directory = URL.applicationSupportDirectory
        let audio: any PracticeAudio
        #if DEBUG && targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-uiTesting") {
            // Both test clients are isolated from Keychain and URLSession.
            if let fallback = SimulatorRecordingFallback.make(arguments) {
                ai = fallback
            } else {
                ai = SimulatorStudioAI(arguments: arguments)
            }
            directory = directory.appendingPathComponent("Smoke")
            let args = arguments
            if let slot = args.firstIndex(of: "-fixtureRun"), slot + 1 < args.count,
               let run = UUID(uuidString: args[slot + 1]) {
                directory = directory.appendingPathComponent(run.uuidString)
            }
            audio = SimulatorRecordingAudio.make(arguments: arguments) ?? TestAudio()
        } else {
            ai = PersonalAI()
            audio = DeviceAudio(content: root)
        }
        #else
        ai = PersonalAI()
        audio = DeviceAudio(content: root)
        #endif
        let repository = LocalStore(content: root, directory: directory)
        _model = State(initialValue: PracticeModel(store: repository, audio: audio))
        let database = ReviewSnapshotStore(directory: directory)
        store = database
        folder = directory
        studio = LocalStudioShelf(directory: directory)
        let index = Bundle.main.bundleURL.appendingPathComponent("Review/index.json")
        let workspace = LocalReviewWorkspace(catalogURL: index, store: database)
        _review = State(initialValue: ReviewModel(storage: workspace))
    }
    #endif

    var body: some Scene {
        WindowGroup {
            #if INSTALL_A
            NavigationStack { InstallProbe() }
            #else
            StudyNavigation(model: model, review: review, reminders: delegate.reminders,
                            store: store, directory: folder, ai: ai, studio: studio,
                            english: language == "en")
                .onChange(of: phase) { _, state in
                    if state == .background { Task { await ai.cancel() } }
                }
            #endif
        }
    }
}
