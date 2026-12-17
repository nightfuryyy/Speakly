import Foundation

/// This build has no verified native identity exchange, independently of web login.
/// There is no retry queue, browser cookie reuse, or automatic upload on a later update.
public enum NativeAccountGate {
    public static let canSignIn = false
    public static let canSync = false

    public static func message(english: Bool) -> String {
        if #available(iOS 17.4, *) {
            return message(english: english, supportsCallback: true)
        }
        return message(english: english, supportsCallback: false)
    }

    static func message(english: Bool, supportsCallback: Bool) -> String {
        let local = english
            ? "Progress stays on this device. Nothing is queued for upload. Use Review to export a backup."
            : "Tiến độ chỉ lưu trên máy này. Không có dữ liệu chờ tải lên. Vào Ôn tập để xuất bản sao lưu."
        let reason: String
        if supportsCallback {
            reason = english ? "Account sync isn’t available in this build."
                : "Bản này chưa hỗ trợ đồng bộ tài khoản."
        } else {
            reason = english ? "This sign-in method requires iOS 17.4 or later and a supported service."
                : "Cách đăng nhập này cần iOS 17.4 trở lên và máy chủ hỗ trợ."
        }
        return local + " " + reason
    }
}

/// Offline contract only. Parsing a GET is not evidence of identity or consent.
/// This never reads the local store, makes a request, or emits a write payload.
enum NativeProgressContract {
    struct Cursor: Equatable, Sendable {
        let scope: String
        let revision: String?
    }

    enum Read: Sendable {
        case disabled
        case signInRequired
        case empty(Cursor)
        case snapshot(Cursor, WebStudyBackup)
    }

    enum Stop: Equatable, Sendable {
        case separateAccounts
        case reviewLatest
        case wait
        case unavailable
    }

    enum Invalid: Error { case response }

    static let groups: Set<String> = [
        "speakly-stats", "speakly-stars", "speakly-review", "speakly-rate",
        "speakly-dictation", "speakly-drills", "speakly-five-minute",
    ]
    static let limit = 96 * 1024
    private typealias Object = [String: Any]

    /// Only documented success shape, including explicit nulls for a new account.
    static func read(_ bytes: Data) throws -> Read {
        guard bytes.count <= limit + 256, let object = try JSONSerialization.jsonObject(with: bytes) as? Object
        else { throw Invalid.response }

        if object.count == 1, let status = object["status"] as? String {
            switch status {
            case "disabled": return .disabled
            case "sign-in": return .signInRequired
            default: throw Invalid.response
            }
        }
        guard Set(object.keys) == ["scope", "revision", "data"],
              let scope = object["scope"] as? String,
              matches(scope, pattern: #"[0-9a-f]{64}"#) else { throw Invalid.response }
        if object["revision"] is NSNull, object["data"] is NSNull {
            return .empty(Cursor(scope: scope, revision: nil))
        }
        guard let revision = object["revision"] as? String,
              matches(revision, pattern: #"[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}"#),
              let data = object["data"] as? Object, !data.isEmpty, Set(data.keys).isSubset(of: groups)
        else { throw Invalid.response }
        let compact = try JSONSerialization.data(withJSONObject: data, options: [.withoutEscapingSlashes])
        guard compact.count <= limit else { throw Invalid.response }
        // Reuse backup.js validators, then narrow to the extra progress.js ID policy.
        let file = try JSONSerialization.data(withJSONObject: ["format": "speakly-backup-1", "data": data] as Object)
        let backup = try WebStudyBackup.read(file)
        guard backup.skippedGroupCount == 0, Set(backup.includedGroups) == Set(data.keys),
              validLessonIDs(data) else { throw Invalid.response }
        return .snapshot(Cursor(scope: scope, revision: revision), backup)
    }

    /// Conflicts never silently retry, restore, or replace another account.
    static func stop(status: Int, reason: String) -> Stop {
        switch (status, reason) {
        case (401, _), (409, "account_changed"): .separateAccounts
        case (409, "revision_changed"): .reviewLatest
        case (429, _): .wait
        default: .unavailable
        }
    }

    private static func matches(_ text: String, pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) == text.startIndex..<text.endIndex
    }

    private static func validLessonIDs(_ data: Object) -> Bool {
        func valid(_ id: String) -> Bool {
            matches(id, pattern: #"[a-z0-9][a-z0-9_-]{0,119}(?:#[0-9]{1,4})?"#)
        }
        if let drills = data["speakly-drills"] as? [String], !drills.allSatisfy(valid) { return false }
        guard let routine = data["speakly-five-minute"] as? Object else { return true }
        var entries = routine["paused"] as? [Object] ?? []
        if let active = routine["active"] as? Object { entries.append(active) }
        for entry in entries {
            guard let id = entry["id"] as? String, valid(id) else { return false }
        }
        for field in ["reviews", "intervals"] {
            if let map = routine[field] as? Object, !map.keys.allSatisfy(valid) { return false }
        }
        return true
    }
}
