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
@MainActor
private func redeemTesterCode(_ code: AISecret, via ai: any AIClient, allowGroq: Bool) async throws -> AIState {
    guard let client = ai as? any ManagedInviteClient else { throw AIFailure(.settings) }
    let revision = await client.snapshot().revision
    try Task.checkCancellation()
    return try await client.activateManagedInvite(code, allowGroq: allowGroq, revision: revision)
}

struct ManagedInviteFlow: ViewModifier {
    static let type = UTType(exportedAs: "com.nightfuryyy.speakly.invite", conformingTo: .data)

    let ai: any AIClient
    let english: Bool
    var picker: Binding<Bool>?
    var codeEntry: Binding<Bool>? = nil
    let renewed: () -> Void
    @Environment(\.scenePhase) private var scene
    @State private var pending: AISecret?
    @State private var task: Task<Void, Never>?
    @State private var notice: String?
    @State private var confirm = false

    private var consent: String { t(
        "Khi kích hoạt, chỉ mã mời được gửi tới máy chủ Speakly (speakly-gemini-probe-sg.onrender.com). Khi bạn chủ động dùng AI, văn bản mới được gửi qua Speakly tới Gemini. Bạn có thể cho phép dùng thêm Groq nếu Gemini không sẵn sàng. Không gửi bản ghi qua quyền này; đừng gửi dữ liệu riêng tư hoặc nhạy cảm.",
        "Activation sends only your code to Speakly (speakly-gemini-probe-sg.onrender.com). Only when you request AI is text sent through Speakly to Gemini. You may also allow Groq if Gemini is unavailable. This permission never sends recordings; do not send private or sensitive information."
    ) }

    func body(content: Content) -> some View {
        let decorated = content
            .alert(t("Kích hoạt AI thử nghiệm?", "Activate beta AI?"), isPresented: $confirm) {
                Button(t("Đủ 18 tuổi · Gemini", "Age 18+ · Gemini")) { activate(allowGroq: false) }
                Button(t("Đủ 18 tuổi · Gemini và Groq", "Age 18+ · Gemini and Groq")) { activate(allowGroq: true) }
                Button(t("Hủy", "Cancel"), role: .cancel) { pending = nil }
            } message: {
                Text(consent)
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
            .sheet(isPresented: codeEntry ?? .constant(false)) {
                ManagedCodeEntry(english: english, disclosure: consent, ai: ai, renewed: renewed)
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
        guard task == nil, let code = pending else { return }
        pending = nil
        task = Task { @MainActor in
            defer { task = nil }
            do {
                let active = try await redeemTesterCode(code, via: ai, allowGroq: allowGroq)
                guard !Task.isCancelled else { return }
                renewed()
                notice = active.managedEnrollmentPersistent
                    ? t("Đã kích hoạt AI văn bản trên iPhone này. Lần sau bạn không cần nhập lại mã.",
                        "Text AI is activated on this iPhone. You won't need to enter the code again.")
                    : t("Đã kích hoạt AI văn bản bằng lời mời có thời hạn.", "Text AI activated with a time-limited invitation.")
            } catch {
                guard !Task.isCancelled else { return }
                notice = t("Chưa kích hoạt được. Kiểm tra kết nối hoặc xin mã mới nếu mã đã dùng hay hết hạn.",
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

/// No automatic clipboard reads. Only native paste/typing; the draft is never persisted.
private struct ManagedCodeEntry: View {
    let english: Bool
    let disclosure: String
    let ai: any AIClient
    let renewed: () -> Void
    @State private var task: Task<Void, Never>?
    @State private var failure = false
    @FocusState private var editing: Bool
    @State private var draft = ""
    @State private var allowGroq = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase

    var body: some View {
        NavigationStack {
            Form {
                HStack {
                    SecureField(english ? "Your private code" : "Mã mời của bạn", text: $draft)
                        .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.asciiCapable)
                        .focused($editing).submitLabel(.done).onSubmit { editing = false }
                        .privacySensitive().accessibilityIdentifier("ai.managedCode")
                    // System paste control: only a deliberate tap supplies clipboard content.
                    PasteButton(payloadType: String.self) { values in
                        guard values.count == 1, let value = values.first else { return }
                        draft = value.utf8.count <= 96 ? value : ""
                        editing = false
                    }
                    .accessibilityLabel(english ? "Paste invitation code" : "Dán mã mời")
                    .accessibilityIdentifier("ai.managedPaste")
                }
                if !draft.isEmpty, (try? ManagedInviteFile.entered(draft)) == nil {
                    Text(english ? "Use the 43-character code from your invitation, including capitals." : "Hãy nhập đủ 43 ký tự trong mã mời, giữ nguyên chữ hoa và chữ thường.")
                        .font(.footnote)
                }
                Text(disclosure).font(.footnote)
                Toggle(english ? "Also allow Groq for text" : "Cho phép dùng thêm Groq cho văn bản", isOn: $allowGroq)
                    .accessibilityIdentifier("ai.managedCodeGroq")
                Button(english ? "I’m 18 or older · Activate" : "Tôi đủ 18 tuổi · Kích hoạt") {
                    guard let code = try? ManagedInviteFile.entered(draft) else { return }
                    activate(code)
                }
                .disabled((try? ManagedInviteFile.entered(draft)) == nil)
                .accessibilityIdentifier("ai.managedCodeActivate")
                if task != nil { ProgressView(english ? "Activating…" : "Đang kích hoạt…") }
                if failure {
                    Text(english ? "Couldn’t activate. Check your connection. If this code was used or expired, request a new one." : "Chưa kích hoạt được. Hãy kiểm tra kết nối; nếu mã đã dùng hoặc hết hạn, hãy xin mã mới.")
                        .accessibilityIdentifier("ai.managedCodeError")
                }
            }
            .disabled(task != nil)
            .navigationTitle(english ? "Tester invitation" : "Mã thử nghiệm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(english ? "Cancel" : "Hủy") { draft = ""; dismiss() }
                        .accessibilityIdentifier("ai.managedCodeCancel")
                }
            }
        }
        .onChange(of: phase) { _, value in if value == .background { draft = ""; dismiss() } }
        .onDisappear { draft = ""; task?.cancel() }
    }

    private func activate(_ code: AISecret) {
        guard task == nil else { return }
        editing = false; failure = false
        let allow = allowGroq
        task = Task { @MainActor in
            defer { task = nil }
            do {
                _ = try await redeemTesterCode(code, via: ai, allowGroq: allow)
                guard !Task.isCancelled else { return }
                draft = ""; renewed(); dismiss()
            } catch { if !Task.isCancelled { failure = true } }
        }
    }
}

struct ManagedAISettingsScreen: View {
    let english: Bool
    let ai: any AIClient
    @State private var choosing = false
    @State private var entering = false
    @State private var epoch: UInt64 = 0

    var body: some View {
        AISettingsScreen(english: english, session: ai, managedInviteEpoch: epoch, openManagedInvite: {
            choosing = true
        }, enterManagedCode: { entering = true })
        .modifier(ManagedInviteFlow(ai: ai, english: english, picker: $choosing, codeEntry: $entering) { epoch &+= 1 })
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
            if let tester = SimulatorStudioAI.isolatedEnrollmentClient(arguments) {
                client = tester
            } else if let fallback = SimulatorRecordingFallback.make(arguments) {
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
