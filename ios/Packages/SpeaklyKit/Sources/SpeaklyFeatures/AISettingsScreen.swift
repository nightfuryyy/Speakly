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
        let action: AIChange
        let revision: UInt64
    }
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

    public var body: some View {
        Form {
            if state.managedBuild { managed }
            if state.managedSessionAvailable && state.useManagedText && !state.enabled {
                Section {
                    Button {
                        showPersonal.toggle()
                    } label: {
                        Label(english ? "Advanced · personal keys" : "Nâng cao · khóa riêng",
                              systemImage: showPersonal ? "chevron.up" : "chevron.down")
                    }
                    .accessibilityIdentifier("ai.showPersonal")
                }
            }
            if !state.managedSessionAvailable || !state.useManagedText || state.enabled || showPersonal {
                personalControls
            }
        }
        .speaklyPage()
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
        } message: { _ in
            Text(english
                 ? "Removes the selected keys from this session and the saved copies on this device. To use them again, enter them again. This will not revoke them at the provider."
                 : "Khóa đã chọn sẽ bị xóa khỏi phiên và khỏi bản lưu trên máy. Để dùng lại, bạn cần nhập lại khóa. Thao tác này không thu hồi khóa tại nhà cung cấp.")
        }
        .onDisappear { stopChecking(); resetDraft(); removal = nil }
        .onChange(of: scene) { _, phase in
            if phase == .background { stopChecking(); resetDraft(); removal = nil }
        }
    }

    @ViewBuilder private var personalControls: some View {
        Section {
            Toggle(state.managedBuild
                   ? (english ? "Enable personal-key AI for this session" : "Bật AI dùng khóa riêng trong phiên này")
                   : (english ? "Enable AI for this session" : "Bật AI trong phiên này"),
                   isOn: Binding(get: { state.enabled }, set: { apply(.enabled($0)) }))
                .accessibilityIdentifier("ai.enabled")
            if state.managedBuild {
                Text(english ? "Text can use the private beta or a personal key. Online recording review and voice features still use personal keys only."
                             : "Văn bản dùng được AI thử nghiệm hoặc khóa riêng. Nhận xét bản thu và giọng đọc trực tuyến vẫn chỉ dùng khóa riêng.")
            } else {
                Text(english ? "Personal keys only. Requests go directly to the selected provider, not Speakly. Server keys are unavailable."
                             : "Chỉ dùng khóa riêng. Gửi thẳng tới dịch vụ đã chọn, không qua Speakly. Chưa có quyền dùng khóa máy chủ.")
            }
            Text(english ? "Session only unless you choose secure storage for a provider. Turning AI off stops requests but does not remove keys. No key files or backups."
                         : "Mặc định chỉ giữ khóa trong phiên, trừ khi bạn chọn lưu an toàn cho từng dịch vụ. Tắt AI sẽ dừng yêu cầu nhưng không xóa khóa. Không xuất khóa ra tệp hay bản sao lưu.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        provider
        if state.locked.contains(state.primary) { lockedStorage }
        else { credentials }
        if state.enabled && state.canOfferBackup { fallback }
        if state.ready && (state.primary == .gemini || state.primary == .groq) { onlineVoice }
        diagnostics
        if !state.locked.isEmpty || state.keyCounts.values.contains(where: { $0 > 0 }) {
            Button(english ? "Forget all keys and turn AI off" : "Xóa tất cả khóa và tắt AI", role: .destructive) {
                askToRemove(english ? "Forget all keys and turn AI off?" : "Xóa tất cả khóa và tắt AI?", .clearAll)
            }
            .accessibilityIdentifier("ai.clear")
        }
    }

    private var managed: some View {
        Section(english ? "Private beta · text AI" : "Bản thử riêng · AI văn bản") {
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
                    Text(english ? "When enabled, the same text may also be sent to Groq if Gemini is unavailable. No recordings are sent."
                                 : "Khi bật, cùng văn bản có thể được gửi tới Groq nếu Gemini không phản hồi. Không gửi bản ghi.")
                        .font(.footnote)
                }
            } else if state.useManagedText {
                Text(english ? "Beta text access is unavailable. Enter a new code or switch to personal keys. Switching won't send any text."
                             : "AI văn bản thử nghiệm hiện không dùng được. Bạn có thể nhập mã mới hoặc chuyển sang khóa riêng. Thao tác chuyển không gửi văn bản.")
                    .accessibilityIdentifier("ai.managedUnavailable")
                Button(english ? "Use personal keys for text" : "Dùng khóa riêng cho văn bản") {
                    apply(.useManagedText(false))
                }
                .accessibilityIdentifier("ai.managedUsePersonal")
            } else {
                Text(english ? "No provider key needed for beta text AI. Use the invitation code sent privately to you."
                             : "Dùng mã mời được gửi riêng để kích hoạt AI văn bản. Bạn không cần khóa API.")
            }
            if !state.managedReadFailed, !state.managedSessionAvailable, let enterManagedCode {
                Button(english ? "Enter tester code" : "Nhập mã thử nghiệm", action: enterManagedCode)
                    .accessibilityIdentifier("ai.managedEnter")
            }
            if !state.managedReadFailed && (state.managedSessionAvailable || state.useManagedText) {
                Button(english ? "Forget beta access on this iPhone" : "Xóa quyền thử nghiệm trên iPhone này",
                       role: .destructive) {
                    apply(.forgetManaged)
                }
                .accessibilityIdentifier("ai.managedForget")
            }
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
                    Text(english ? "On overload or a model-specific limit, text tasks can try one other listed Gemini model."
                                 : "Với tác vụ văn bản, khi quá tải hoặc hết hạn mức riêng của model, có thể thử thêm một model Gemini trong danh sách.")
                        .font(.footnote)
                } else {
                    Text(state.model(for: state.primary))
                    if state.primary == .compatible {
                        Text(english ? "Remove this key before changing the endpoint or model. Text only. No automatic provider switch."
                                     : "Xóa khóa này trước khi đổi địa chỉ hoặc model. Chỉ gửi văn bản, không tự đổi dịch vụ.")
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
        Text(english ? "Only the five reviewed HTTPS endpoints. Do not paste OpenAI or Azure keys. Text only; no fallback."
                     : "Chỉ hỗ trợ 5 địa chỉ HTTPS đã duyệt. Không dán khóa OpenAI hay Azure. Chỉ gửi chữ, không chuyển dịch vụ.")
            .font(.footnote)
    }

    private var lockedStorage: some View {
        Section(state.primary.title) {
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
                    let change = AIChange.add(vendor: state.primary, secret: AISecret(draft), confirmed: confirmed,
                                              base: endpoint, model: model)
                    draft = ""
                    confirmed = false
                    apply(change)
                }
                .accessibilityIdentifier("ai.add")
                .disabled(!confirmed || !valid)
            }
            if count > 0 {
                Toggle(english ? "Remember this provider’s keys on this device" : "Nhớ khóa của dịch vụ này trên máy",
                       isOn: Binding(get: { state.remembered.contains(state.primary) },
                                     set: { apply(.remember(state.primary, $0)) }))
                    .accessibilityIdentifier("ai.remember")
                Text(english ? "Includes future keys for this provider. Available only when unlocked, no iCloud sync. Turning this off removes the saved copy but keeps the keys for this session. AI and sharing permissions reset on relaunch."
                             : "Áp dụng cả cho khóa thêm sau của dịch vụ này. Chỉ đọc được khi mở khóa, không đồng bộ iCloud. Tắt sẽ xóa bản đã lưu, vẫn giữ khóa trong phiên. Khi mở lại app, AI và quyền dự phòng mặc định tắt.")
                    .font(.footnote)
            }
            if count > 1 {
                Toggle(english ? "These projects or organizations have independent limits. Try one spare key on 429."
                               : "Các dự án hoặc tổ chức này có hạn mức độc lập. Thử thêm một khóa khi gặp 429.",
                       isOn: Binding(get: { state.independent.contains(state.primary) },
                                     set: { apply(.independent(state.primary, $0)) }))
            }
        }
    }

    private var fallback: some View {
        Section(english ? "Gemini → Groq" : "Dự phòng Gemini → Groq") {
            LabeledSwitchRow(
                title: english ? "If Gemini is unavailable, allow Groq to receive the text and context of this task."
                               : "Khi Gemini không xử lý được, cho phép Groq nhận văn bản và ngữ cảnh của tác vụ này.",
                identifier: "ai.textFallback",
                isOn: Binding(get: { state.textFallback }, set: { apply(.textFallback($0)) })
            )
            Text(english ? "Text fallback never authorizes sending your voice."
                         : "Cho phép dự phòng văn bản không đồng nghĩa với cho phép gửi bản ghi.")
                .font(.footnote)
            if session is any CloudReviewClient {
                LabeledSwitchRow(
                    title: english ? "Allow recording fallback to Groq" : "Cho phép dự phòng bản ghi qua Groq",
                    identifier: "ai.recordingFallback",
                    isOn: Binding(get: { state.recordingFallback }, set: { apply(.recordingFallback($0)) })
                )
                Text(english
                     ? "Only after you confirm a review. On a temporary or regional error, Groq may receive the recording, transcript and sentence. If a transcript exists, retries use text only. After a Groq error, wait at least 5 s, retry once, then try Gemini once more. Turning this off stops pending retries."
                     : "Chỉ áp dụng khi bạn xác nhận gửi bản ghi. Nếu Gemini tạm lỗi hoặc từ chối khu vực, Groq có thể nhận bản ghi, bản chép và câu mẫu. Khi đã có bản chép, các lượt sau chỉ gửi chữ. Nếu Groq lỗi, chờ ít nhất 5 giây, thử lại một lần rồi thử Gemini lần cuối. Tắt để dừng các lượt chưa gửi.")
                    .font(.footnote)
            }
        }
    }

    private var onlineVoice: some View {
        Section(english ? "Optional AI voice" : "Giọng AI tùy chọn") {
            let target = state.primary
            let first: AIVoice = target == .gemini ? .kore : .hannah
            Text(english ? "Only when you tap Read: send the visible text to \(state.destination) for speech. No audio upload, no provider fallback. Offline playback remains available."
                         : "Chỉ khi bấm Đọc: gửi đoạn chữ đang hiển thị tới \(state.destination) để tạo giọng. Không tải bản thu lên, không tự đổi dịch vụ. Vẫn dùng được giọng trên máy.")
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
            Text(english ? "A model test sends a fixed greeting, uses quota and never switches providers. Listed models may not have free quota."
                         : "Thử model gửi một lời chào cố định, dùng hạn mức và không đổi dịch vụ. Model trong danh sách chưa chắc còn lượt miễn phí.")
                .font(.footnote)
            if !notice.isEmpty { Text(notice).accessibilityIdentifier("ai.notice") }
        }
    }

    private func askToRemove(_ title: String, _ action: AIChange) {
        stopChecking()
        removal = Removal(title: title, action: action, revision: state.revision)
    }

    private func resetDraft() {
        endpoint = ""
        model = ""
        draft = ""
        confirmed = false
    }

    private func stopChecking() {
        token = UUID()
        check?.cancel()
        check = nil
    }

    private func apply(_ action: AIChange) {
        stopChecking()
        saving = true
        notice = ""
        let revision = state.revision
        Task { @MainActor in
            defer { saving = false }
            do { state = try await session.apply(action, revision: revision) }
            catch {
                state = await session.snapshot()
                notice = ((error as? AIFailure) ?? AIFailure(.settings)).message(english: english)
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
            Text(english
                 ? "Gemini API is for professional or business development, ages 18+. Not for consumer apps or audiences likely to include minors. Check region and billing rules."
                 : "Gemini API dành cho lập trình viên từ 18 tuổi, phục vụ công việc hoặc kinh doanh. Không dùng cho ứng dụng tiêu dùng hoặc có khả năng có người dưới 18 tuổi sử dụng. Hãy kiểm tra khu vực và gói dịch vụ.")
            Text(english
                 ? "On unpaid services Google may use inputs and outputs to improve products, including human review. Do not send personal, confidential or sensitive content."
                 : "Ở gói miễn phí, Google có thể dùng dữ liệu gửi và nhận để cải tiến sản phẩm, kể cả qua người đánh giá. Không gửi dữ liệu cá nhân, bí mật hoặc nhạy cảm.")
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
