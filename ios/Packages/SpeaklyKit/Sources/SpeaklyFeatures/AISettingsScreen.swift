#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// The service owns configured keys. The view keeps only an unsubmitted,
/// masked draft and never reads a saved credential back from the service.
public struct AISettingsScreen: View {
    private let english: Bool
    private let session: any AIClient
    private let managedInviteEpoch: UInt64
    private let openManagedInvite: (@MainActor () -> Void)?
    private let enterManagedCode: (@MainActor () -> Void)?
    @State private var state = AIState()
    @State private var showPersonal = false
    @State private var ready = false
    @State private var saving = false
    @State private var check: Task<Void, Never>?
    @State private var token = UUID()
    @State private var notice = ""
    @State private var draft = ""
    @State private var confirmed = false
    @State private var endpoint = ""
    private struct Removal {
        let title: String
        let message: String
        let action: AIChange
        let revision: UInt64
    }
    /// Show a failed change next to the control that caused it, not at the end of the form.
    private enum Place { case managed, session, provider, credentials, fallback, voice, all }
    private struct Failure { let place: Place, message: String }
    @State private var failure: Failure?
    @State private var draftVersion = 0
    @State private var removal: Removal?
    @State private var model = ""
    @State private var example = "Could you repeat that, please?"
    @Environment(\.scenePhase) private var scene

    public init(english: Bool, session: any AIClient, managedInviteEpoch: UInt64 = 0,
                openManagedInvite: (@MainActor () -> Void)? = nil, enterManagedCode: (@MainActor () -> Void)? = nil) {
        self.english = english
        self.session = session
        self.managedInviteEpoch = managedInviteEpoch
        self.openManagedInvite = openManagedInvite
        self.enterManagedCode = enterManagedCode
    }

    /// Keys, an enabled toggle or unreadable saved keys mean the personal route is in use.
    private var personalConfigured: Bool {
        state.enabled || !state.locked.isEmpty || state.keyCounts.values.contains { $0 > 0 }
    }

    /// Without the beta there is only one route. With it, personal keys open on request,
    /// or when the beta is set up but not used for text.
    private var personalVisible: Bool {
        !state.managedBuild || personalConfigured || showPersonal
            || (state.managedSessionAvailable && !state.useManagedText)
    }

    public var body: some View {
        SpeaklyForm {
            if state.managedBuild && !state.managedSessionAvailable && !personalConfigured {
                Section {
                    Text(english ? "How would you like to use AI?" : "Bạn muốn dùng AI theo cách nào?")
                        .font(.headline)
                    Text(english ? "AI is optional. You can always practise offline."
                                 : "AI là tùy chọn. Bạn vẫn luyện được ngoại tuyến.")
                        .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                }
            }
            if state.managedBuild { managed }
            if state.managedBuild && !personalConfigured
                && !(state.managedSessionAvailable && !state.useManagedText) {
                Section {
                    Button {
                        showPersonal.toggle()
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Label(english ? "Use my own key" : "Dùng khóa của tôi",
                                  systemImage: showPersonal ? "chevron.up" : "key")
                            Text(english ? "Gemini, Groq and advanced AI features."
                                         : "Gemini, Groq và các tính năng AI nâng cao.")
                                .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                        }
                    }
                    .accessibilityIdentifier("ai.showPersonal")
                }
            }
            if personalVisible {
                personalControls
            }
        }
        .disabled(!ready || saving)
        .navigationTitle(english ? "AI settings" : "Cài đặt AI")
        .task(id: managedInviteEpoch) { state = await session.snapshot(); ready = true }
        .alert(removal?.title ?? "", isPresented: Binding(
            get: { removal != nil }, set: { if !$0 { removal = nil } }
        ), presenting: removal) { request in
            Button(english ? "Remove" : "Xóa", role: .destructive) {
                guard request.revision == state.revision, !saving else { return }
                resetDraft()
                apply(request.action)
            }
            .accessibilityIdentifier("ai.confirmDelete")
            Button(english ? "Cancel" : "Hủy", role: .cancel) {}
        } message: { request in
            Text(request.message)
        }
        .onDisappear { stopChecking(); resetDraft(); removal = nil }
        .onChange(of: scene) { _, phase in
            // Learners leave to copy a key. Clear the secret, not the service and model they chose.
            if phase == .background { stopChecking(); clearSecret(); removal = nil }
        }
    }

    @ViewBuilder private var personalControls: some View {
        Section {
            failureNote(.session)
            // These sections can disappear with the very change that failed.
            if !showsFallback { failureNote(.fallback) }
            if !showsVoice { failureNote(.voice) }
            Toggle(state.managedBuild
                   ? (english ? "Enable personal-key AI for this session" : "Bật AI dùng khóa riêng trong phiên này")
                   : (english ? "Enable AI for this session" : "Bật AI trong phiên này"),
                   isOn: Binding(get: { state.enabled }, set: { apply(.enabled($0)) }))
                .accessibilityIdentifier("ai.enabled")
            HStack {
                Text(english ? "Requests go straight to the provider you choose." : "Gửi thẳng tới dịch vụ bạn chọn, không qua Speakly.")
                    .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                Spacer(minLength: 0)
                SpeaklyInfoButton(english ? "About personal keys" : "Về khóa riêng",
                                  message: english
                    ? "Recording review and AI voice use personal keys only. Keys stay in this session unless you choose secure storage for a provider. Turning AI off stops requests but keeps keys. Keys are never exported to files or backups."
                    : "Nhận xét bản thu và giọng AI chỉ dùng khóa riêng. Khóa chỉ giữ trong phiên, trừ khi bạn chọn lưu an toàn cho từng dịch vụ. Tắt AI sẽ dừng yêu cầu nhưng không xóa khóa. Khóa không bao giờ được xuất ra tệp hay bản sao lưu.")
            }
        }
        if let voices = SampleVoiceNote.names(state.sampleVoices, english: english) {
            Section(english ? "Lesson samples" : "Nghe mẫu trong bài") {
                Text(english
                     ? "The sample button in bundled lessons may send the sentence to \(voices) and use quota. Turn off AI voice to use offline playback."
                     : "Nút nghe mẫu ở bài có sẵn có thể gửi câu đó tới \(voices) và dùng hạn mức. Tắt giọng AI để nghe ngoại tuyến.")
                    .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                    .accessibilityIdentifier("ai.samples")
            }
        }
        provider
        if state.locked.contains(state.primary) { lockedStorage }
        else { credentials }
        if showsFallback { fallback }
        if showsVoice { onlineVoice }
        diagnostics
        if !state.locked.isEmpty || state.keyCounts.values.contains(where: { $0 > 0 }) {
            Button(english ? "Forget all keys and turn AI off" : "Xóa tất cả khóa và tắt AI", role: .destructive) {
                askToRemove(english ? "Forget all keys and turn AI off?" : "Xóa tất cả khóa và tắt AI?", .clearAll)
            }
            .accessibilityIdentifier("ai.clear")
        }
        failureNote(.all)
    }

    private var showsFallback: Bool { state.enabled && state.canOfferBackup }
    private var showsVoice: Bool { state.ready && (state.primary == .gemini || state.primary == .groq) }

    private var managed: some View {
        Section(english ? "I have an invitation code · text AI" : "Tôi có mã mời · AI văn bản") {
            failureNote(.managed)
            if state.managedReadFailed {
                Text(english ? "Unlock this iPhone and retry reading beta access."
                             : "Mở khóa iPhone rồi thử đọc lại quyền thử nghiệm.")
                Button(english ? "Retry" : "Thử lại") {
                    Task { state = await session.snapshot() }
                }
                .accessibilityIdentifier("ai.managedRetry")
            } else if state.managedSessionAvailable {
                if state.managedEnrollmentPersistent {
                    Text(english ? "This iPhone is activated. You don’t need to enter the code again." : "iPhone này đã kích hoạt. Bạn không cần nhập lại mã.")
                        .accessibilityIdentifier("ai.managedPersistent")
                } else {
                    Text(english ? "Text AI activated for a limited time." : "Đã kích hoạt quyền AI văn bản có thời hạn.")
                }
                Toggle(english ? "Use Speakly beta for text" : "Dùng AI thử nghiệm Speakly cho văn bản",
                       isOn: Binding(get: { state.useManagedText }, set: { apply(.useManagedText($0)) }))
                    .accessibilityIdentifier("ai.managedRoute")
                if state.useManagedText {
                    Text(state.textDestination)
                    Toggle(english ? "Allow text fallback to Groq" : "Cho phép gửi văn bản tới Groq khi cần",
                           isOn: Binding(get: { state.managedAllowGroq }, set: { apply(.managedGroq($0)) }))
                        .accessibilityIdentifier("ai.managedGroq")
                    Text(english ? "Text only; recordings are never sent." : "Chỉ gửi văn bản, không gửi bản ghi.")
                        .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                }
            } else if state.useManagedText {
                Text(english ? "Beta text AI is unavailable. Enter a new code or use personal keys."
                             : "AI văn bản thử nghiệm không còn dùng được. Nhập mã mới hoặc dùng khóa riêng.")
                    .accessibilityIdentifier("ai.managedUnavailable")
                Button(english ? "Use personal keys for text" : "Dùng khóa riêng cho văn bản") {
                    apply(.useManagedText(false))
                }
                .accessibilityIdentifier("ai.managedUsePersonal")
            } else {
                Text(english ? "Text AI provided by Speakly. No API key needed; recordings are never sent."
                             : "AI văn bản do Speakly cung cấp. Không cần khóa API, không gửi bản ghi.")
                    .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
            }
            if !state.managedReadFailed, !state.managedSessionAvailable, let enterManagedCode {
                Button(english ? "Enter tester code" : "Nhập mã thử nghiệm", action: enterManagedCode)
                    .accessibilityIdentifier("ai.managedEnter")
            }
            if !state.managedReadFailed && (state.managedSessionAvailable || state.useManagedText) {
                Button(english ? "Forget beta access on this iPhone" : "Xóa quyền thử nghiệm trên iPhone này",
                       role: .destructive) {
                    stopChecking()  // A finishing check changes the revision this removal is tied to.
                    let next = state.ready
                        ? (english ? "Text AI will use your personal key instead."
                                   : "AI văn bản sẽ chuyển sang dùng khóa riêng của bạn.")
                        : (english ? "Text AI stops working on this iPhone."
                                   : "AI văn bản sẽ ngừng hoạt động trên iPhone này.")
                    removal = Removal(
                        title: english ? "Forget beta access?" : "Xóa quyền thử nghiệm?",
                        message: next + " " + inviteWarning,
                        action: .forgetManaged, revision: state.revision)
                }
                .accessibilityIdentifier("ai.managedForget")
            }
            // Without personal keys their section, and its own copy of this message, is hidden.
            if !personalVisible { failureNote(.all) }
            if !state.managedReadFailed, let openManagedInvite {
                Button(english ? "Choose invitation file" : "Chọn tệp mời", action: openManagedInvite)
                    .accessibilityIdentifier("ai.managedImport")
            }
        }
    }

    private var count: Int { state.keyCounts[state.primary] ?? 0 }
    private var canAdd: Bool { state.primary == .gemini || state.primary == .groq ? count < 100 : count == 0 }
    private var valid: Bool {
        AIContract.accepts(draft, vendor: state.primary, base: endpoint)
            && (state.primary != .compatible || AIContract.validModel(model))
    }

    private var provider: some View {
        Section(english ? "Provider and model" : "Nhà cung cấp và model") {
            failureNote(.provider)
            Picker(english ? "Provider" : "Dịch vụ", selection: Binding(
                get: { state.primary }, set: { resetDraft(); apply(.primary($0)) }
            )) {
                ForEach(AIVendor.allCases, id: \.self) { vendor in
                    Text(vendor.title + " · " + (state.locked.contains(vendor) ? "!" : String(state.keyCounts[vendor] ?? 0))).tag(vendor)
                }
            }
            .accessibilityIdentifier("ai.vendor")
            if state.primary == .gemini {
                GeminiTermsNotice(english: english)
            }
            if state.destination == "openrouter.ai" || (state.primary == .compatible && endpoint == AIContract.presets[0].1) {
                OpenRouterDisclosure(english: english)
            }
            if state.primary == .compatible && count == 0 {
                custom
            } else {
                Text(state.destination)
                if state.primary == .gemini {
                    if state.available?.isEmpty == true {
                        Text(english ? "No matching model. Check again or change keys." : "Chưa có model phù hợp. Kiểm tra lại hoặc đổi khóa.")
                    } else {
                        Picker("Model", selection: Binding(
                            get: { state.geminiModel }, set: { apply(.geminiModel($0)) }
                        )) {
                            ForEach(state.available ?? AIContract.gemini, id: \.self) { Text($0).tag($0) }
                        }
                    }

                } else {
                    Text(state.model(for: state.primary))
                    if state.primary == .compatible {
                        Text(english ? "Remove the key to change endpoint or model." : "Xóa khóa để đổi địa chỉ hoặc model.")
                            .font(.footnote)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var custom: some View {
        Picker("Base URL", selection: Binding(
            get: { endpoint }, set: { resetDraft(); endpoint = $0 }
        )) {
            Text(english ? "Choose a service" : "Chọn dịch vụ").tag("")
            ForEach(AIContract.presets.indices, id: \.self) { i in
                Text(AIContract.presets[i].0).tag(AIContract.presets[i].1)
            }
        }
        if !endpoint.isEmpty {
            Text(endpoint + "/chat/completions")
            TextField("vendor/model", text: $model)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .onChange(of: model) { _, _ in draft = ""; confirmed = false }
        }
        Text(english ? "Five reviewed endpoints only. No OpenAI or Azure keys." : "Chỉ 5 địa chỉ đã duyệt. Không dùng khóa OpenAI hay Azure.")
            .font(.footnote)
    }

    private var lockedStorage: some View {
        Section(state.primary.title) {
            failureNote(.credentials)  // A failed save locks the provider and replaces its key list.
            Text(english ? "Cannot verify these saved keys or their removal. Unlock this device and retry. No requests to this provider."
                         : "Chưa xác nhận được việc đọc hoặc xóa khóa. Mở khóa thiết bị và thử lại. Không gửi yêu cầu đến dịch vụ này.")
            Button(english ? "Retry loading saved keys" : "Thử đọc lại khóa") { apply(.reloadLocked(state.primary)) }
            Button(english ? "Delete saved keys" : "Xóa khóa đã lưu", role: .destructive) {
                let title = english ? "Delete all saved keys for " : "Xóa tất cả khóa đã lưu cho "
                askToRemove(title + state.primary.title + "?", .discardLocked(state.primary))
            }
        }
    }

    private var credentials: some View {
        Section(state.primary.title + " · \(count) " + (english ? "personal keys" : "khóa riêng")) {
            failureNote(.credentials)
            ForEach(0..<count, id: \.self) { index in
                Button((english ? "Remove key #" : "Xóa khóa số ") + String(index + 1), role: .destructive) {
                    let title = english ? "Remove key #" : "Xóa khóa số "
                    askToRemove(title + String(index + 1) + " · " + state.primary.title + "?",
                                .remove(vendor: state.primary, index: index))
                }
                .accessibilityIdentifier("ai.remove.\(index)")
            }
            if canAdd && (state.primary != .compatible || (!endpoint.isEmpty && AIContract.validModel(model))) {
                SecureField(english ? "Personal API key" : "Khóa API cá nhân", text: $draft)
                    .privacySensitive()
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .accessibilityIdentifier("ai.key")
                    .onChange(of: draft) { _, _ in confirmed = false }
                if !draft.isEmpty && !valid {
                    Text(english ? "Check the key type and selected provider." : "Kiểm tra định dạng khóa và nơi cấp.")
                }
                Toggle(english ? "I trust this endpoint and have checked the free plan, costs and permissions."
                               : "Tôi tin cậy địa chỉ này và đã kiểm tra gói miễn phí, chi phí và quyền của khóa.",
                       isOn: $confirmed)
                .accessibilityIdentifier("ai.consent")
                Button(english ? "Use this key" : "Dùng khóa này") {
                    let typed = draft
                    let change = AIChange.add(vendor: state.primary, secret: AISecret(typed), confirmed: confirmed,
                                              base: endpoint, model: model)
                    clearSecret()
                    let version = draftVersion
                    // A rejected key goes back into the field to be corrected, unless the learner
                    // left the screen or the app meanwhile.
                    apply(change) { if draftVersion == version { draft = typed } }
                }
                .accessibilityIdentifier("ai.add")
                .disabled(!confirmed || !valid)
            }
            if count > 0 {
                Toggle(english ? "Remember this provider’s keys on this device" : "Nhớ khóa của dịch vụ này trên máy",
                       isOn: Binding(get: { state.remembered.contains(state.primary) },
                                     set: { apply(.remember(state.primary, $0)) }))
                    .accessibilityIdentifier("ai.remember")
                HStack {
                    Text(english ? "Only on this iPhone, never iCloud." : "Chỉ lưu trên iPhone này, không đồng bộ iCloud.")
                        .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                    Spacer(minLength: 0)
                    SpeaklyInfoButton(english ? "About saved keys" : "Về khóa đã lưu", message: english
                        ? "Includes future keys for this provider. Readable only while the iPhone is unlocked. Turning this off removes the saved copy but keeps the keys for this session. AI and fallback permissions reset when the app reopens."
                        : "Áp dụng cả cho khóa thêm sau của dịch vụ này. Chỉ đọc được khi iPhone đang mở khóa. Tắt sẽ xóa bản đã lưu nhưng vẫn giữ khóa trong phiên. Khi mở lại app, AI và quyền dự phòng mặc định tắt.")
                }
            }
            if count > 1 {
                Toggle(english ? "Try a spare key when one hits its limit" : "Thử khóa dự phòng khi một khóa hết hạn mức",
                       isOn: Binding(get: { state.independent.contains(state.primary) },
                                     set: { apply(.independent(state.primary, $0)) }))
            }
        }
    }

    private var fallback: some View {
        Section(english ? "Gemini → Groq" : "Dự phòng Gemini → Groq") {
            failureNote(.fallback)
            LabeledSwitchRow(
                title: english ? "If Gemini is unavailable, allow Groq to receive the text and context of this task."
                               : "Khi Gemini không xử lý được, cho phép Groq nhận văn bản và ngữ cảnh của tác vụ này.",
                identifier: "ai.textFallback",
                isOn: Binding(get: { state.textFallback }, set: { apply(.textFallback($0)) })
            )
            Text(english ? "This never allows sending your voice." : "Không bao gồm việc gửi bản ghi.")
                .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
            if session is any CloudReviewClient {
                LabeledSwitchRow(
                    title: english ? "Allow recording fallback to Groq" : "Cho phép dự phòng bản ghi qua Groq",
                    identifier: "ai.recordingFallback",
                    isOn: Binding(get: { state.recordingFallback }, set: { apply(.recordingFallback($0)) })
                )
                HStack {
                    Text(english ? "Only after you confirm a review." : "Chỉ khi bạn xác nhận gửi bản ghi.")
                        .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                    Spacer(minLength: 0)
                    SpeaklyInfoButton(english ? "About recording fallback" : "Về dự phòng bản ghi", message: english
                        ? "On a temporary or regional Gemini error, Groq may receive the recording, transcript and sentence. If a transcript exists, retries send text only. After a Groq error Speakly waits at least 5 s, retries once, then tries Gemini once more. Turning this off stops pending retries."
                        : "Nếu Gemini tạm lỗi hoặc từ chối khu vực, Groq có thể nhận bản ghi, bản chép và câu mẫu. Khi đã có bản chép, các lượt sau chỉ gửi chữ. Nếu Groq lỗi, Speakly chờ ít nhất 5 giây, thử lại một lần rồi thử Gemini lần cuối. Tắt để dừng các lượt chưa gửi.")
                }
            }
        }
    }

    private var onlineVoice: some View {
        Section(english ? "Optional AI voice" : "Giọng AI tùy chọn") {
            failureNote(.voice)
            let target = state.primary
            let first: AIVoice = target == .gemini ? .kore : .hannah
            Text(english ? "Sends the visible text to \(state.destination) only when you tap Read."
                         : "Chỉ gửi đoạn chữ đang hiển thị tới \(state.destination) khi bạn bấm Đọc.")
            if target == .groq {
                Text(english ? "Your Groq organization must already have accepted the Orpheus terms."
                             : "Tổ chức Groq của bạn cần chấp nhận điều khoản Orpheus trước.")
            }
            LabeledSwitchRow(
                title: english ? "Allow this voice service for this session" : "Cho phép dịch vụ đọc này trong phiên",
                identifier: "ai.voice.consent",
                isOn: Binding(get: { state.voice != nil }, set: { apply(.voice($0 ? first : nil)) })
            )
            if let voice = state.voice {
                Text(voice.model)
                Picker(english ? "Voice" : "Giọng", selection: Binding(
                    get: { voice }, set: { apply(.voice($0)) }
                )) {
                    ForEach(AIVoice.allCases.filter { $0.vendor == target }, id: \.self) { Text($0.rawValue).tag($0) }
                }
                TextField(english ? "Short English text" : "Câu tiếng Anh ngắn", text: $example, axis: .vertical)
                    .autocorrectionDisabled().privacySensitive()
                    .accessibilityIdentifier("ai.voice.input")
                AISpeechButton(english: english, session: session, text: example)
                    .id(state.revision)
            }
        }
    }

    private var diagnostics: some View {
        Section(english ? "Checks and limits" : "Kiểm tra và hạn mức") {
            Text(english ? "\(state.requests[state.primary] ?? 0) requests to this provider this session. This is not your remaining quota."
                         : "\(state.requests[state.primary] ?? 0) yêu cầu tới dịch vụ này trong phiên. Không phải hạn mức còn lại.")
            if state.primary == .gemini, let url = URL(string: "https://aistudio.google.com/docs/rate-limits") {
                Link(english ? "View rate limits" : "Xem hạn mức", destination: url)
            }
            if check != nil {
                ProgressView(english ? "Checking…" : "Đang kiểm tra…")
                Button(english ? "Cancel" : "Hủy") { stopChecking() }
            } else {
                if state.primary == .gemini {
                    Button(english ? "Check models with key #1" : "Kiểm tra model bằng khóa số 1") { inspect(list: true) }
                        .disabled(!state.enabled || count == 0)
                        .accessibilityIdentifier("ai.list")
                }
                Button(english ? "Try selected model" : "Thử model đã chọn") { inspect(list: false) }
                    .disabled(!state.ready).accessibilityIdentifier("ai.probe")
            }
            Text(english ? "A test sends a fixed greeting and uses quota." : "Thử model gửi một lời chào cố định và dùng hạn mức.")
                .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
            if !notice.isEmpty { Text(notice).accessibilityIdentifier("ai.notice") }
        }
    }

    private var inviteWarning: String {
        english ? "The invitation code may not work again, so you could need a new one."
                : "Mã mời cũ có thể không dùng lại được, khi đó bạn cần xin mã mới."
    }

    private func askToRemove(_ title: String, _ action: AIChange) {
        stopChecking()
        // Forgetting everything also deletes the beta invitation, which cannot simply be typed again.
        var invite = ""
        if case .clearAll = action, state.managedSessionAvailable || state.managedReadFailed {
            invite = (english ? " This also removes beta access from this iPhone. "
                              : " Quyền thử nghiệm trên iPhone này cũng bị xóa. ") + inviteWarning
        }
        removal = Removal(
            title: title,
            message: (english
                ? "Removes the selected keys from this session and the saved copies on this device. To use them again, enter them again. This will not revoke them at the provider."
                : "Khóa đã chọn sẽ bị xóa khỏi phiên và khỏi bản lưu trên máy. Để dùng lại, bạn cần nhập lại khóa. Thao tác này không thu hồi khóa tại nhà cung cấp.") + invite,
            action: action, revision: state.revision)
    }

    @ViewBuilder private func failureNote(_ place: Place) -> some View {
        if let failure, failure.place == place {
            Label(failure.message, systemImage: "exclamationmark.triangle")
                .font(.callout).foregroundStyle(SpeaklyWeb.danger)
                .accessibilityIdentifier("ai.failure")
        }
    }

    private func place(of action: AIChange) -> Place {
        switch action {
        case .useManagedText, .managedGroq, .forgetManaged: .managed
        case .add, .remove, .remember, .independent, .reloadLocked, .discardLocked: .credentials
        case .primary, .geminiModel: .provider
        case .textFallback, .recordingFallback: .fallback
        case .voice: .voice
        case .clearAll: .all
        case .enabled: .session
        }
    }

    private func clearSecret() {
        draftVersion &+= 1
        draft = ""
        confirmed = false
    }

    private func resetDraft() {
        endpoint = ""
        model = ""
        clearSecret()
    }

    private func stopChecking() {
        token = UUID()
        check?.cancel()
        check = nil
    }

    private func apply(_ action: AIChange, onFailure: (@MainActor () -> Void)? = nil) {
        stopChecking()
        saving = true
        failure = nil
        notice = ""
        let revision = state.revision
        Task { @MainActor in
            defer { saving = false }
            do { state = try await session.apply(action, revision: revision) }
            catch {
                state = await session.snapshot()
                let message = ((error as? AIFailure) ?? AIFailure(.settings)).message(english: english)
                failure = Failure(place: place(of: action), message: message)
                onFailure?()
                announceResult(message)
            }
        }
    }

    private func inspect(list: Bool) {
        stopChecking()
        let id = token
        let revision = state.revision
        notice = ""
        check = Task { @MainActor in
            let message: String
            do {
                if list {
                    let result = try await session.listModels(revision: revision)
                    message = english ? "\(result.count) compatible models." : "\(result.count) model phù hợp."
                } else {
                    try await session.probe(revision: revision)
                    message = english ? "The selected model replied." : "Model đã chọn đã phản hồi."
                }
            } catch {
                message = ((error as? AIFailure) ?? AIFailure(.unavailable)).message(english: english)
            }
            let current = await session.snapshot()
            guard !Task.isCancelled, id == token else { return }
            state = current
            notice = message
            check = nil
        }
    }
}

struct GeminiTermsNotice: View {
    let english: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                // The free-tier data use stays visible: it decides what a learner should send.
                Text(english ? "18+. On the free tier Google may use what you send. Don't send private data."
                             : "Từ 18 tuổi. Ở gói miễn phí, Google có thể dùng dữ liệu bạn gửi. Đừng gửi thông tin riêng tư.")
                Spacer(minLength: 0)
                SpeaklyInfoButton(english ? "Gemini API terms" : "Điều khoản Gemini API", message: english
                    ? "Gemini API is for professional or business development, ages 18+, not for consumer apps likely to include minors. On unpaid services Google may use inputs and outputs to improve products, including human review. Check region and billing rules."
                    : "Gemini API dành cho người từ 18 tuổi, phục vụ công việc hoặc kinh doanh, không dùng cho ứng dụng tiêu dùng có thể có người dưới 18 tuổi. Ở gói miễn phí, Google có thể dùng dữ liệu gửi và nhận để cải tiến sản phẩm, kể cả qua người đánh giá. Hãy kiểm tra khu vực và gói dịch vụ.")
            }
            if let url = URL(string: "https://aistudio.google.com/docs/terms") {
                Link(english ? "Read Gemini API terms" : "Đọc điều khoản Gemini API", destination: url)
                    .buttonStyle(.borderless)
            }
        }
        .font(.footnote)
    }
}

struct OpenRouterDisclosure: View {
    let english: Bool
    var body: some View {
        Text(english
             ? "OpenRouter forwards your text to a model provider. The provider may vary and have its own privacy policy."
             : "OpenRouter chuyển văn bản tới bên chạy model. Bên nhận có thể thay đổi và áp dụng chính sách bảo mật riêng.")
            .font(.footnote)
            .accessibilityIdentifier("ai.routerDisclosure")
    }
}
#endif
