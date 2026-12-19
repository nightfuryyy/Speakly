import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SpeaklyCore

/// A private invitation is a tiny, local, single-purpose document. Never follow a URL
/// supplied in the document or load a learner's file into the provider transport.
public enum ManagedInviteFile {
    public static let maximumEntryBytes = 96

    /// Local syntax only. No value here indicates that a code exists or grants access.
    public enum EntryFormat: Sendable, Equatable {
        case empty, incomplete(Int), invalid, complete
    }

    private static func codeByte(_ byte: UInt8) -> Bool {
        (65...90).contains(byte) || (97...122).contains(byte) || (48...57).contains(byte) || byte == 45 || byte == 95
    }

    static func valid(_ code: String) -> Bool {
        code.utf8.count == 43 && code.utf8.allSatisfy(codeByte)
    }

    /// Accept one bare code or one exact TESTER_KEY= assignment. Trim only outer
    /// ASCII whitespace; never interpret URLs, quoted values, shell syntax or extra lines.
    private static func inspect(_ raw: String) -> (EntryFormat, AISecret?) {
        guard raw.utf8.count <= maximumEntryBytes else { return (.invalid, nil) }
        let text = raw.trimmingCharacters(in: CharacterSet(charactersIn: " \t\r\n"))
        guard !text.isEmpty else { return (.empty, nil) }
        let label = "TESTER_KEY="
        let code = text.utf8.starts(with: label.utf8) ? String(decoding: text.utf8.dropFirst(label.utf8.count), as: UTF8.self) : text
        if valid(code) { return (.complete, AISecret(code)) }
        let n = code.utf8.count
        return n < 43 && code.utf8.allSatisfy(codeByte) ? (.incomplete(n), nil) : (.invalid, nil)
    }

    public static func format(of raw: String) -> EntryFormat { inspect(raw).0 }

    public static func entered(_ raw: String) throws -> AISecret {
        guard let code = inspect(raw).1 else { throw AIFailure(.managedInvite) }
        return code
    }

    public static func read(_ url: URL) throws -> AISecret {
        guard url.isFileURL, (url.host ?? "").isEmpty || url.host == "localhost",
              url.pathExtension.lowercased() == "speaklyinvite" else { throw AIFailure(.managedInvite) }
        #if os(iOS)
        let scope = url.startAccessingSecurityScopedResource()
        defer { if scope { url.stopAccessingSecurityScopedResource() } }
        #endif
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true,
              let length = info.fileSize, (43...45).contains(length) else { throw AIFailure(.managedInvite) }
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        guard let data = try file.read(upToCount: 46),
              (43...45).contains(data.count), var s = String(data: data, encoding: .ascii) else { throw AIFailure(.managedInvite) }
        if s.hasSuffix("\r\n") { s.removeLast() } else if s.hasSuffix("\n") { s.removeLast() }
        guard valid(s) else { throw AIFailure(.managedInvite) }
        return AISecret(s)
    }
}

protocol ManagedTokenVault: Sendable {
    func read() throws -> Data?
    func replace(_ data: Data?) throws
}

#if os(iOS)
struct DeviceManagedTokenVault: ManagedTokenVault {
    private let area = DeviceSecretArea(service: "com.nightfuryyy.speakly.ios.private-text.v1")
    func read() throws -> Data? { try area.read("test-session") }
    func replace(_ data: Data?) throws {
        if let data { try area.store(data, account: "test-session") }
        else { try area.delete("test-session") }
    }
}
#endif

struct ManagedGrant: Codable, Sendable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    let token: String
    let expiresAt: Int64
    let refreshToken: String
    let refreshExpiresAt: Int64?
    // Absent on existing Keychain items and old-server grants. Missing expiry alone is never sufficient.
    var enrollment: String? = nil
    static let persistentVersion = "tester-v1"
    var isPersistent: Bool { enrollment == Self.persistentVersion && refreshExpiresAt == nil }
    func canRenew(at now: Date) -> Bool {
        if isPersistent { return true }
        return enrollment == nil && (refreshExpiresAt ?? 0) > Int64(now.timeIntervalSince1970)
    }
    var description: String { "<redacted>" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: EmptyCollection<(label: String?, value: Any)>()) }
    func validate(now: Date, allowExpiredAccess: Bool = false) throws {
        let t = Int64(now.timeIntervalSince1970)
        guard ManagedTextChannel.validBearer(token), ManagedTextChannel.validBearer(refreshToken),
              token != refreshToken, expiresAt > 0, canRenew(at: now),
              // The server issues 15-minute access; allow at most two minutes of clock skew.
              expiresAt <= t + 17 * 60, allowExpiredAccess || expiresAt > t else { throw AIFailure(.managedInvite) }
        if !isPersistent {
            guard let refreshExpiresAt, expiresAt <= refreshExpiresAt, refreshExpiresAt <= t + 32 * 86_400
            else { throw AIFailure(.managedInvite) }
        }
    }
}

struct ManagedStoredGrant: Codable, Sendable {
    // A revoked selected route can persist without retaining any credential.
    var grant: ManagedGrant?
    var selected: Bool
    var allowGroq: Bool
}

/// Text-only wire: exact paths on one first-party origin. No arbitrary endpoint,
/// provider headers, cookies, audio, learner records or raw server diagnostics.
struct ManagedTextChannel: Sendable {
    let transport: any AIHTTPTransport
    let vault: any ManagedTokenVault
    static let origin = "https://speakly-gemini-probe-sg.onrender.com"
    enum Route: String, CaseIterable { case session, refresh, text }
    static func isAllowedURL(_ url: URL) -> Bool {
        Route.allCases.contains { url.absoluteString == origin + "/v1/mobile/" + $0.rawValue }
    }
    static func validBearer(_ s: String) -> Bool {
        (16...512).contains(s.utf8.count) && s.utf8.allSatisfy { (33...126).contains($0) }
    }
    private func post(_ route: Route, body: Data, bearer: String? = nil) async throws -> Data {
        guard let url = URL(string: Self.origin + "/v1/mobile/" + route.rawValue), Self.isAllowedURL(url),
              (route == .session) == (bearer == nil), bearer.map(Self.validBearer) ?? true else { throw AIFailure(.settings) }
        guard body.count <= 96 * 1024 else { throw AIFailure(.schema) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 45)
        request.httpMethod = "POST"; request.httpBody = body; request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        // Old servers ignore the capability and still issue valid, seven-day legacy grants.
        if route == .session { request.setValue(ManagedGrant.persistentVersion, forHTTPHeaderField: "X-Speakly-Enrollment") }
        if let bearer { request.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization") }
        try Task.checkCancellation()
        let reply: AIHTTPReply
        do { reply = try await transport.send(request) }
        catch is CancellationError { throw AIFailure(.cancelled) }
        catch let failure as AIFailure { throw failure }
        catch { throw AIFailure((error as? URLError)?.code == .timedOut ? .timeout : .network) }
        try Task.checkCancellation()
        guard reply.status == 200 else {
            switch reply.status {
            case 401: throw AIFailure(.managedInvite, status: 401)
            case 403: throw AIFailure(.permission, status: 403)
            case 429: throw AIFailure(.quota, status: 429, retrySeconds: reply.retryAfter.flatMap(Int.init).map { min(max(1, $0), 86400) })
            case 300...399: throw AIFailure(.redirect)
            case 400...499: throw AIFailure(.schema, status: reply.status)
            default: throw AIFailure(.unavailable, status: reply.status)
            }
        }
        guard !reply.data.isEmpty, reply.data.count <= (route == .text ? 512 * 1_024 : 4_096) else { throw AIFailure(.schema) }
        return reply.data
    }

    func exchange(code: AISecret, now: Date) async throws -> ManagedGrant {
        guard ManagedInviteFile.valid(code.raw) else { throw AIFailure(.managedInvite) }
        let raw = try await post(.session, body: JSONEncoder().encode(["code": code.raw]))
        guard let grant = try? JSONDecoder().decode(ManagedGrant.self, from: raw),
              grant.token != code.raw, grant.refreshToken != code.raw else { throw AIFailure(.schema) }
        try grant.validate(now: now)
        return grant
    }

    func renew(_ grant: ManagedGrant, now: Date) async throws -> ManagedGrant {
        try grant.validate(now: now, allowExpiredAccess: true)
        struct Access: Decodable { let token: String; let expiresAt: Int64 }
        let raw = try await post(.refresh, body: Data("{}".utf8), bearer: grant.refreshToken)
        guard let access = try? JSONDecoder().decode(Access.self, from: raw) else { throw AIFailure(.schema) }
        let next = ManagedGrant(token: access.token, expiresAt: access.expiresAt,
                                refreshToken: grant.refreshToken, refreshExpiresAt: grant.refreshExpiresAt, enrollment: grant.enrollment)
        // A malformed success is not revocation: fail this request without erasing a valid enrollment.
        do { try next.validate(now: now) } catch { throw AIFailure(.schema) }
        return next
    }

    func generate(system: String, user: String, allowGroq: Bool, grant: ManagedGrant) async throws -> AITextResult {
        struct Input: Encodable { let system: String; let user: String; let allowGroq: Bool }
        struct Output: Decodable { let text: String; let provider: String; let model: String }
        guard ![grant.token, grant.refreshToken].contains(where: { system.contains($0) || user.contains($0) }) else { throw AIFailure(.permission) }
        let body = try JSONEncoder().encode(Input(system: system, user: user, allowGroq: allowGroq))
        let bytes = try await post(.text, body: body, bearer: grant.token)
        guard let output = try? JSONDecoder().decode(Output.self, from: bytes),
              !output.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, output.text.utf8.count <= 128 * 1024,
              AIContract.validModel(output.model), let provider = AIVendor(rawValue: output.provider),
              provider == .gemini || (allowGroq && provider == .groq),
              ![grant.token, grant.refreshToken].contains(where: { output.text.contains($0) || output.model.contains($0) })
        else { throw AIFailure(.schema) }
        return AITextResult(text: output.text, provider: provider, model: output.model)
    }
}
