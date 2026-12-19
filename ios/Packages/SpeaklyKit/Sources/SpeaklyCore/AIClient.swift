import Foundation

public enum AIVendor: String, CaseIterable, Sendable {
    case gemini, groq, router, compatible
    public var title: String {
        switch self {
        case .gemini: "Gemini"
        case .groq: "Groq"
        case .router: "OpenRouter Free"
        case .compatible: "OpenAI-compatible"
        }
    }
}

/// Exact v60 allowlist, not a promise of availability or free quota.
public enum AIContract {
    public static let gemini = [
        "gemini-3.5-flash-lite", "gemini-3.6-flash", "gemini-3.8-flash",
        "gemini-3.1-flash-lite", "gemini-4-hydrogen"
    ]
    public static let groq = "qwen/qwen3.8-27b"
    public static let router = "openrouter/free"
    public static let presets = [
        ("OpenRouter", "https://openrouter.ai/api/v1"),
        ("Groq", "https://api.groq.com/openai/v1"),
        ("DeepSeek", "https://api.deepseek.com"),
        ("Mistral", "https://api.mistral.ai/v1"),
        ("Together AI", "https://api.together.xyz/v1")
    ]
    public static let geminiOrigin = "https://generativelanguage.googleapis.com"

    // Only reviewed v60 origins and their exact paths. No lookalikes, ports,
    // userinfo, localhost, direct OpenAI/Azure endpoints, redirects or queries.
    public static func compatibleBase(_ input: String) -> String? {
        guard input.utf8.count <= 250 else { return nil }
        var base = input.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        let suffix = "/chat/completions"
        if base.hasSuffix(suffix) { base.removeLast(suffix.count) }
        return presets.first { $0.1 == base }?.1
    }

    public static func validModel(_ model: String) -> Bool {
        guard (1...150).contains(model.utf8.count),
              model.range(of: #"^[A-Za-z0-9][A-Za-z0-9._:/-]*\z"#, options: .regularExpression) != nil
        else { return false }
        return !["sk-", "gsk_", "aq.", "aiza", "server-"].contains { model.lowercased().hasPrefix($0) }
    }

    public static func accepts(_ key: String, vendor: AIVendor, base: String = "") -> Bool {
        guard (1...400).contains(key.utf8.count), key.utf8.allSatisfy({ (33...126).contains($0) }) else { return false }
        let prefix = key.lowercased()
        guard !["sk-proj-", "sk-svcacct-", "sk-admin-", "server-"].contains(where: prefix.hasPrefix),
              !prefix.contains("t3blbkfj") else { return false }
        let pattern: String
        switch vendor {
        case .gemini: pattern = #"^(?:AIza|AQ\.)[a-zA-Z0-9._-]+$"#
        case .groq: pattern = #"^gsk_[a-zA-Z0-9_-]+$"#
        case .router: pattern = #"^sk-or-[a-zA-Z0-9_-]+$"#
        case .compatible:
            guard let base = compatibleBase(base) else { return false }
            if prefix.hasPrefix("sk-or-") { return base == presets[0].1 && accepts(key, vendor: .router) }
            if prefix.hasPrefix("gsk_") { return base == presets[1].1 && accepts(key, vendor: .groq) }
            if prefix.hasPrefix("aq.") || prefix.hasPrefix("aiza") { return false }
            return base != presets[0].1 && base != presets[1].1
        }
        return key.range(of: pattern, options: .regularExpression) != nil
    }
}

/// Never Codable or printable. Only the opt-in secure store can persist a value.
public struct AISecret: Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    package let raw: String
    public init(_ value: String) { raw = value }
    public var description: String { "<redacted>" }
    public var debugDescription: String { description }
    public var customMirror: Mirror { Mirror(self, children: EmptyCollection<(label: String?, value: Any)>()) }
}

public struct AIState: Sendable {
    public package(set) var revision: UInt64 = 0
    public package(set) var enabled = false
    public package(set) var remembered: Set<AIVendor> = []
    public package(set) var locked: Set<AIVendor> = []
    public package(set) var primary: AIVendor = .gemini
    public package(set) var geminiModel = AIContract.gemini[0]
    public package(set) var available: [String]?
    public package(set) var compatibleBase = ""
    public package(set) var compatibleModel = ""
    public package(set) var keyCounts: [AIVendor: Int] = [:]
    public package(set) var requests: [AIVendor: Int] = [:]
    public package(set) var textFallback = false
    public package(set) var recordingFallback = false
    public package(set) var voice: AIVoice?
    public package(set) var independent: Set<AIVendor> = []

    // Private-test text access is independent of personal provider credentials.
    // Recording, live microphone and TTS continue to require their own BYOK readiness.
    public package(set) var managedBuild = false
    public package(set) var managedReadFailed = false
    public package(set) var managedSessionAvailable = false
    public package(set) var managedEnrollmentPersistent = false
    public package(set) var useManagedText = false
    public package(set) var managedAllowGroq = false
    public var textReady: Bool { useManagedText ? managedSessionAvailable : ready }
    public var textDestination: String {
        guard useManagedText else { return destination }
        return managedAllowGroq ? "Speakly → Gemini / Groq" : "Speakly → Gemini"
    }

    public init() {}

    public func model(for vendor: AIVendor) -> String {
        switch vendor {
        case .gemini: geminiModel
        case .groq: AIContract.groq
        case .router: AIContract.router
        case .compatible: compatibleModel
        }
    }

    public var destination: String {
        switch primary {
        case .gemini: "generativelanguage.googleapis.com"
        case .groq: "api.groq.com"
        case .router: "openrouter.ai"
        case .compatible: URL(string: compatibleBase)?.host ?? ""
        }
    }

    public var ready: Bool {
        enabled && !destination.isEmpty && (keyCounts[primary] ?? 0) > 0 &&
            (primary != .gemini || available?.contains(geminiModel) != false)
    }

    public var canOfferBackup: Bool {
        primary == .gemini && (keyCounts[.gemini] ?? 0) > 0 && (keyCounts[.groq] ?? 0) > 0
    }
}

public enum AIChange: Sendable {
    case enabled(Bool)
    case remember(AIVendor, Bool)
    case discardLocked(AIVendor)
    case reloadLocked(AIVendor)
    case primary(AIVendor)
    case geminiModel(String)
    case add(vendor: AIVendor, secret: AISecret, confirmed: Bool, base: String, model: String)
    case remove(vendor: AIVendor, index: Int)
    case independent(AIVendor, Bool)
    case textFallback(Bool)
    case recordingFallback(Bool)
    case voice(AIVoice?)
    case clearAll
    case useManagedText(Bool), managedGroq(Bool), forgetManaged
}

public struct AITextResult: Sendable {
    public let text: String
    public let provider: AIVendor
    public let model: String
    public init(text: String, provider: AIVendor, model: String) {
        self.text = text
        self.provider = provider
        self.model = model
    }
}

public protocol AIClient: Sendable {
    func snapshot() async -> AIState
    func apply(_ change: AIChange, revision: UInt64) async throws -> AIState
    func generate(system: String, user: String, revision: UInt64) async throws -> AITextResult
    func listModels(revision: UInt64) async throws -> [String]
    func probe(revision: UInt64) async throws
    func speak(text: String, revision: UInt64) async throws
    func cancel() async
}

/// An invitation activates only the optional private text route. It grants
/// no permission to send text, a microphone, a recording, or past activity.
public protocol ManagedInviteClient: AIClient {
    func activateManagedInvite(_ code: AISecret, allowGroq: Bool, revision: UInt64) async throws -> AIState
}

public struct AIFailure: Error, Sendable, Equatable {
    public enum Kind: String, Sendable {
        case disabled, settings, key, billing, permission, audio, schema, model, region, quota
        case unavailable, timeout, network, cancelled, redirect, storage, storageSize, managedInvite
    }
    public enum Scope: Sendable { case model, project, global }

    public let kind: Kind
    public let status: Int?
    public let retrySeconds: Int?
    public let scope: Scope

    public init(_ kind: Kind, status: Int? = nil, retrySeconds: Int? = nil, scope: Scope = .project) {
        self.kind = kind
        self.status = status
        self.retrySeconds = retrySeconds
        self.scope = scope
    }

    public func message(english: Bool) -> String {
        let title: String = switch kind {
        case .managedInvite: english ? "The private invitation or test access is invalid or expired. Open a fresh invitation in Speakly." : "Lời mời hoặc quyền dùng thử không còn hiệu lực. Hãy mở lời mời mới bằng Speakly."
        case .disabled: english ? "Enable AI and add a key." : "Hãy bật AI và thêm khóa."
        case .settings: english ? "Check provider, endpoint and model." : "Kiểm tra dịch vụ, địa chỉ và model."
        case .key: english ? "Check the key and its provider. Do not reuse a key." : "Kiểm tra khóa và nhà cung cấp. Không nhập khóa trùng."
        case .billing: english ? "Check the project’s billing settings." : "Kiểm tra gói và thanh toán của dự án."
        case .permission: english ? "Request not authorized." : "Chưa được phép gửi."
        case .audio: english ? "Audio unavailable or invalid." : "Không có âm thanh hợp lệ để phát."
        case .schema: english ? "Unexpected response format." : "Phản hồi không đúng định dạng."
        case .model: english ? "Model not available." : "Model chưa khả dụng."
        case .region: english ? "Region not supported." : "Khu vực chưa được hỗ trợ."
        case .quota: english ? "Rate limit reached." : "Đã chạm hạn mức."
        case .unavailable: english ? "Provider unavailable." : "Dịch vụ chưa sẵn sàng."
        case .timeout: english ? "Request timed out." : "Đã hết thời gian chờ."
        case .network: english ? "Check the connection." : "Kiểm tra kết nối."
        case .cancelled: english ? "Stopped. Check current settings." : "Đã dừng. Kiểm tra lại cài đặt."
        case .redirect: english ? "Redirect blocked." : "Đã chặn chuyển hướng."
        case .storage: english ? "Cannot verify the saved keys. Unlock this device and retry." : "Chưa xác nhận được khóa đã lưu. Mở khóa máy và thử lại."
        case .storageSize: english ? "Too many keys to save securely. Reduce the list." : "Quá nhiều khóa để lưu an toàn. Hãy bớt khóa."
        }
        let code = status.map { " (HTTP \($0))" } ?? ""
        let wait = retrySeconds.map { english ? " Retry in \($0) s." : " Thử lại sau \($0) giây." } ?? ""
        return title + code + wait
    }
}
