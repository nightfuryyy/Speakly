import Foundation
import SpeaklyCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum OwnerIssue: Error { case expired, invalid, limited, unavailable }

public struct OwnerText: Decodable, Identifiable, Sendable {
    public let id, sourceGroup, evidence, titleVi, titleEn, type, level, topic: String
    public let promptEn, promptVi, answerEn, answerVi, explanationVi: String
    public let choices, choicesVi: [String]?
    public let phraseEn, phraseVi: String?
}

public struct OwnerTrack: Decodable, Identifiable, Sendable {
    public let id, seconds: Int
    public let group, vi, en, source, line: String
    public let ready: Bool?
}

/// A separate short-lived session for each presentation. No shared cookies, redirects or stored credentials.
public actor OwnerLibrary {
    static let origin = ServiceHosts.siteOrigin
    enum Route {
        case login, status, logout, text, audio(Bool), track(Int)
        var auth: Bool {
            switch self { case .login, .status, .logout: true; default: false }
        }
        func request(input: Data? = nil) throws -> URLRequest {
            let path: String
            switch self {
            case .login: path = "owner-auth/login"
            case .status: path = "owner-auth/status"
            case .logout: path = "owner-auth/logout"
            case .text: path = "private-text"
            case .audio(let refresh): path = "private-audio" + (refresh ? "?refresh=1" : "")
            case .track(let id):
                guard (1...200).contains(id) else { throw OwnerIssue.invalid }
                path = "private-audio/\(id).mp3"
            }
            guard let url = URL(string: OwnerLibrary.origin + "/__speakly/" + path) else { throw OwnerIssue.invalid }
            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
            request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
            if auth { request.setValue("owner-auth", forHTTPHeaderField: "x-speakly") }
            if let input {
                guard auth, input.count <= 1024 else { throw OwnerIssue.invalid }
                request.httpMethod = "POST"
                request.httpBody = input
                request.setValue(OwnerLibrary.origin, forHTTPHeaderField: "Origin")
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            }
            return request
        }
    }

    static func texts(_ data: Data) throws -> [OwnerText] {
        struct Result: Decodable { let rows: [OwnerText] }
        let rows = try JSONDecoder().decode(Result.self, from: data).rows
        guard (1...500).contains(rows.count), Set(rows.map(\.id)).count == rows.count else { throw OwnerIssue.invalid }
        for row in rows {
            guard ["speaking","writing","reading","vocabulary","grammar","mcq"].contains(row.type),
                  [row.id,row.titleVi,row.titleEn,row.promptEn,row.promptVi,row.answerEn,row.answerVi,row.explanationVi]
                    .allSatisfy({ !$0.isEmpty && $0.utf16.count <= 3000 }),
                  (row.phraseEn == nil) == (row.phraseVi == nil) else { throw OwnerIssue.invalid }
            if let options = row.choices {
                guard (2...6).contains(options.count), Set(options).count == options.count,
                      let index = options.firstIndex(of: row.answerEn) else { throw OwnerIssue.invalid }
                if let vi = row.choicesVi, vi.count != options.count || vi[index] != row.answerVi { throw OwnerIssue.invalid }
            } else if row.type == "mcq" || row.choicesVi != nil { throw OwnerIssue.invalid }
        }
        return rows
    }

    static func tracks(_ data: Data) throws -> [OwnerTrack] {
        struct Status: Decodable { let state: String }
        struct Result: Decodable { let rows: [OwnerTrack]; let availability: Status }
        let result = try JSONDecoder().decode(Result.self, from: data)
        let rows = result.rows
        guard ["confirmed", "unavailable", "stale"].contains(result.availability.state),
              (1...200).contains(rows.count), Set(rows.map(\.id)).count == rows.count,
              rows.allSatisfy({ (1...200).contains($0.id) && $0.seconds > 0 &&
                  ["tech", "jobs", "office"].contains($0.group) &&
                  ($0.ready != nil) == (result.availability.state == "confirmed") })
        else { throw OwnerIssue.invalid }
        return rows
    }

    #if os(iOS) || os(macOS)
    private let session: URLSession
    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 40
        config.httpCookieAcceptPolicy = .always
        session = URLSession(configuration: config, delegate: PublicLessonRestrictions(), delegateQueue: nil)
    }
    deinit { session.invalidateAndCancel() }

    private func read(_ route: Route, input: Data? = nil, limit: Int = 4096) async throws -> Data {
        let request = try route.request(input: input)
        try Task.checkCancellation()
        let (stream, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.url == request.url else { throw OwnerIssue.invalid }
        if http.statusCode == 404, !route.auth {
            // The Worker hides both revoked access and missing tracks behind a 404.
            let status = try JSONDecoder().decode(Status.self, from: await read(.status))
            throw status.authenticated ? OwnerIssue.unavailable : OwnerIssue.expired
        }
        if [401,403,404].contains(http.statusCode) { throw OwnerIssue.expired }
        if http.statusCode == 429 { throw OwnerIssue.limited }
        let mime: String
        if case .track = route { mime = "audio/mpeg" } else { mime = "application/json" }
        guard http.statusCode == 200, http.mimeType == mime, http.expectedContentLength <= Int64(limit) else {
            throw OwnerIssue.unavailable
        }
        // Pre-size from the declared length (already checked against the cap) and keep
        // enforcing the cap while streaming, instead of growing Data one byte at a time.
        var buffer = [UInt8]()
        let declared = http.expectedContentLength
        buffer.reserveCapacity(declared > 0 ? Int(min(declared, Int64(limit))) : 64 * 1024)
        for try await byte in stream {
            guard buffer.count < limit else { throw OwnerIssue.invalid }
            buffer.append(byte)
            if buffer.count & 0xFFFF == 0 { try Task.checkCancellation() }
        }
        try Task.checkCancellation()
        return Data(buffer)
    }

    private struct Status: Decodable, Sendable { let authenticated: Bool; let expiresAt: Double }

    public func login(username: String, password: String) async throws -> Date {
        let body = try JSONEncoder().encode(["username": username, "password": password])
        _ = try await read(.login, input: body)
        let status = try JSONDecoder().decode(Status.self, from: await read(.status))
        let expiry = Date(timeIntervalSince1970: status.expiresAt / 1000)
        guard status.authenticated, expiry > Date() else { throw OwnerIssue.expired }
        return expiry
    }
    public func lessons() async throws -> [OwnerText] { try Self.texts(await read(.text, limit: 12_000_000)) }
    public func audio(refresh: Bool) async throws -> [OwnerTrack] { try Self.tracks(await read(.audio(refresh), limit: 2_000_000)) }
    public func play(_ id: Int) async throws -> Data { try await read(.track(id), limit: 32_000_000) }
    public func close() async {
        _ = try? await read(.logout, input: Data("{}".utf8))
        session.invalidateAndCancel()
    }
    #endif
}
