import SpeaklyDesign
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
    let active = try await client.activateManagedInvite(code, allowGroq: allowGroq, revision: revision)
    guard active.managedSessionAvailable, active.useManagedText else { throw AIFailure(.schema) }
    return active
}

/// Use only bounded local messages. A rejection alone does not tell us why;
/// never quote an error body or the entered code.
private func managedActivationFailure(_ error: any Error, english: Bool) -> String {
    let failure = error as? AIFailure
    if let status = failure?.status, [401, 403, 409, 410].contains(status) {
        return english
            ? "Speakly didn’t accept this code. It may be incorrect, expired or already used. Ask for a new invitation."
            : "Speakly không chấp nhận mã này. Mã có thể sai, đã hết hạn hoặc đã dùng. Hãy xin mã mời mới."
    }
    switch failure?.kind {
    case .network, .timeout:
        return english ? "No confirmation from Speakly. Check your internet connection and try again."
            : "Chưa nhận được xác nhận từ Speakly. Hãy kiểm tra kết nối mạng rồi thử lại."
    case .quota:
        return english ? "Too many attempts. Wait a while, then try again."
            : "Đã thử quá nhiều lần. Hãy chờ một lúc rồi thử lại."
    case .storage:
        return english ? "This iPhone couldn’t save beta access. Unlock it and try again."
            : "iPhone chưa lưu được quyền thử nghiệm. Hãy mở khóa máy rồi thử lại."
    default:
        return english ? "Couldn’t confirm activation with Speakly. Try again later."
            : "Chưa xác nhận được việc kích hoạt với Speakly. Hãy thử lại sau."
    }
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
        "Chỉ mã mời được gửi tới \(ServiceHosts.managedAI). Khi bạn dùng AI, văn bản đi qua Speakly tới Gemini (và Groq nếu bạn cho phép); không gửi bản ghi. Đừng gửi thông tin riêng tư.",
        "Only your code is sent to \(ServiceHosts.managedAI). When you use AI, text goes through Speakly to Gemini (and Groq if you allow it); recordings are never sent. Don't send private information."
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
                notice = managedActivationFailure(error, english: english)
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
    @State private var failure: String?
    @State private var activated: Bool? // non-nil only after a verified, saved grant; value = persistent
    @FocusState private var editing: Bool
    @State private var draft = ""
    @State private var oversized = false
    @State private var allowGroq = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase

    private var format: ManagedInviteFile.EntryFormat { oversized ? .invalid : ManagedInviteFile.format(of: draft) }

    private var formatHint: String {
        switch format {
        case .empty:
            return english ? "Paste your 43-character invitation code, or the whole TESTER_KEY=… line."
                : "Dán mã mời gồm 43 ký tự hoặc dán cả dòng TESTER_KEY=…"
        case .incomplete(let count):
            return english ? "\(count)/43 characters. The code hasn’t been sent."
                : "Đã nhập \(count)/43 ký tự. Mã chưa được gửi."
        case .invalid:
            return english ? "Invalid format. Use one 43-character code (letters, digits, - or _), with or without TESTER_KEY=."
                : "Sai định dạng. Mã gồm 43 ký tự: chữ, số, dấu - hoặc _. Bạn có thể dán kèm TESTER_KEY=."
        case .complete:
            return english ? "Format looks right. Speakly hasn’t verified the code yet."
                : "Mã đúng định dạng. Máy chủ Speakly chưa xác nhận mã."
        }
    }

    var body: some View {
        NavigationStack {
            SpeaklyForm {
                if let persistent = activated {
                    Text(english ? "Speakly confirmed: text AI is active on this iPhone."
                                 : "Speakly đã xác nhận: AI văn bản đã kích hoạt trên iPhone này.")
                        .font(.headline).accessibilityIdentifier("ai.managedCodeSuccess")
                    Text(persistent
                         ? (english ? "You don’t need to enter the code again while access is active." : "Bạn không cần nhập lại mã chừng nào quyền này còn hiệu lực.")
                         : (english ? "This invitation grants time-limited access." : "Quyền dùng thử theo lời mời này có thời hạn."))
                    Button(english ? "Done" : "Xong") { dismiss() }
                        .accessibilityIdentifier("ai.managedCodeDone")
                } else if task != nil {
                    ProgressView(english ? "Waiting for Speakly to verify your code…" : "Đang chờ Speakly xác nhận mã…")
                        .accessibilityIdentifier("ai.managedCodeProgress")
                } else {
                    entry
                }
            }
            .navigationTitle(english ? "Tester invitation" : "Mã thử nghiệm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if activated == nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(english ? "Cancel" : "Hủy") { close() }
                            .accessibilityIdentifier("ai.managedCodeCancel")
                    }
                }
            }
        }
        // Testers switch to a chat app to copy the code. Clear the secret and stop any request,
        // but keep this sheet so they can paste when they return.
        .onChange(of: phase) { _, value in if value == .background { task?.cancel(); draft = "" } }
        .onDisappear { draft = ""; task?.cancel() }
    }

    @ViewBuilder private var entry: some View {
        HStack {
            SecureField(english ? "Your private code" : "Mã mời của bạn",
                        text: Binding(get: { draft }, set: { replaceDraft($0) }))
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.asciiCapable)
                .focused($editing).submitLabel(.done).onSubmit { editing = false }
                .privacySensitive().accessibilityIdentifier("ai.managedCode")
            PasteButton(payloadType: String.self) { values in
                guard values.count == 1, let value = values.first else { return }
                replaceDraft(value)
                editing = false
            }
            .accessibilityLabel(english ? "Paste invitation code" : "Dán mã mời")
            .accessibilityIdentifier("ai.managedPaste")
        }
        if let failure {
            Text(failure).font(.callout).foregroundStyle(SpeaklyWeb.danger)
                .accessibilityIdentifier("ai.managedCodeError")
        } else {
            Text(formatHint).font(.callout)
                .accessibilityIdentifier("ai.managedCodeFormat")
        }
        Text(disclosure).font(.footnote)
        Toggle(english ? "Also allow Groq for text" : "Cho phép dùng thêm Groq cho văn bản", isOn: $allowGroq)
            .accessibilityIdentifier("ai.managedCodeGroq")
        Button(english ? "I’m 18 or older · Activate" : "Tôi đủ 18 tuổi · Kích hoạt") {
            guard let code = try? ManagedInviteFile.entered(draft) else { return }
            activate(code)
        }
        .disabled(format != .complete)
        .accessibilityIdentifier("ai.managedCodeActivate")
    }

    private func replaceDraft(_ raw: String) {
        failure = nil
        oversized = raw.utf8.count > ManagedInviteFile.maximumEntryBytes
        draft = oversized ? "" : raw
    }

    private func close() {
        task?.cancel()
        draft = ""
        dismiss()
    }

    private func activate(_ code: AISecret) {
        guard task == nil, activated == nil else { return }
        editing = false
        failure = nil
        let allow = allowGroq
        task = Task { @MainActor in
            defer { task = nil }
            do {
                let active = try await redeemTesterCode(code, via: ai, allowGroq: allow)
                guard !Task.isCancelled else { return }
                draft = ""
                activated = active.managedEnrollmentPersistent
                renewed()
            } catch {
                guard !Task.isCancelled else { return }
                failure = managedActivationFailure(error, english: english)
            }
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
        let database = ReviewSnapshotStore(directory: directory)
        let index = Bundle.main.bundleURL.appendingPathComponent("Review/index.json")
        let workspace = LocalReviewWorkspace(catalogURL: index, store: database)
        let reviewModel = ReviewModel(storage: workspace)
        let learning = LearningFileStore(content: Bundle.main.bundleURL.appendingPathComponent("Learning"),
                                         directory: directory, transferStore: database,
                                         onSharedWrite: { reviewModel.refresh() })
        learningStore = learning
        let positions = LocalStore(content: root, directory: directory)
        let audio = fixtureAudio ?? TodayPracticeAudio(device: DeviceAudio(content: root), library: learning,
                                                       online: client as? any SampleVoiceClient)
        _model = State(initialValue: PracticeModel(store: TodayTopicRepository(positions: positions, library: learning),
                                                  audio: audio, wordAudio: wordAudio, onCompletedTurn: { promptID in
            if let id = LearningCard.webSentenceID(for: promptID) {
                reviewModel.change(.practice(id, SpeakingStats.localDay(Date())))
            }
        }))
        store = database
        folder = directory
        // Restore the closed-code history and note a previous run that ended in the foreground.
        SupportLog.shared.open(directory: directory)
        MetricReports.shared.start()
        studio = LocalStudioShelf(directory: directory)
        loadBundledSearchRows = { try await workspace.bundledSearchRows() }
        _review = State(initialValue: reviewModel)
        _learningShelf = State(initialValue: LearningShelf(store: learning, onPractice: { id in
            reviewModel.change(.practice(id, SpeakingStats.localDay(Date())))
        }, session: client, makeAudio: { card in
            #if DEBUG && targetEnvironment(simulator)
            if SimulatorReviewReminder.isolated, ProcessInfo.processInfo.arguments.contains("-exerciseRoutineAudio") {
                return TestAudio()
            }
            #endif
            return LearningAudio(card: card, device: DeviceAudio(content: root), online: client as? any SampleVoiceClient)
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
                .task(id: phase, priority: .utility) {
                    if phase == .active { await LocalSpeech.prepareBundledVoice() }
                }
                .onChange(of: phase) { _, state in
                    if state == .background { Task { await ai.cancel() } }
                    // Only a run that ends while active leaves the session marker behind.
                    if state == .background { SupportLog.shared.sessionActive(false) }
                    if state == .active { SupportLog.shared.sessionActive(true) }
                }
            #endif
        }
    }
}
