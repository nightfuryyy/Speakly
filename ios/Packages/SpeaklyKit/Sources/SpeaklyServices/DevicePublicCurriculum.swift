import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SpeaklyCore

#if os(iOS) || os(macOS)
final class PublicLessonRestrictions: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let tls = challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust
        completionHandler(tls ? .performDefaultHandling : .cancelAuthenticationChallenge, nil)
    }

    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge,
                    completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let tls = challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust
        completionHandler(tls ? .performDefaultHandling : .cancelAuthenticationChallenge, nil)
    }
}
#endif

/// No configurable origin, identity, database, key, referrer, private library,
/// or signed URL. Never copy the session of a signed-in web user.
public actor DevicePublicCurriculum: PublicCurriculumTransport, PronunciationLibrary {
    private let pronunciation = BundlePronunciationLibrary(
        root: Bundle.main.bundleURL.appendingPathComponent("Pronunciation")
    )

    public func catalog() async throws -> PronunciationCatalog {
        try await pronunciation.catalog()
    }

    public init() {}

    static func request(kind: CurriculumKind, after: String?) throws -> URLRequest {
        guard CurriculumKind.loadable.contains(kind) else { throw PublicCurriculumError.unsupported }
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = ServiceHosts.site
        parts.path = "/__speakly/content"
        var query = [URLQueryItem(name: "kind", value: kind.rawValue)]
        if let after {
            guard kind.validCursor(after) else { throw PublicCurriculumError.cursor }
            query.append(URLQueryItem(name: "after", value: after))
        }
        parts.queryItems = query
        guard let url = parts.url else { throw PublicCurriculumError.invalidPage }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        request.httpMethod = "GET"
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    static func validate(_ response: HTTPURLResponse, request: URLRequest) throws {
        guard response.url == request.url, response.statusCode == 200,
              response.mimeType?.lowercased() == "application/json",
              response.expectedContentLength <= Int64(PublicCurriculum.pageLimit)
        else { throw PublicCurriculumError.unavailable }
    }

#if os(iOS) || os(macOS)
    // A screen can fetch many pages; create neither the session nor its
    // delegate until the user first taps Fetch. No shared persistent state.
    private var connection: URLSession?
    deinit { connection?.invalidateAndCancel() }
    private func session() -> URLSession {
        if let connection { return connection }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 12
        configuration.timeoutIntervalForResource = 12
        let new = URLSession(configuration: configuration, delegate: PublicLessonRestrictions(), delegateQueue: nil)
        connection = new
        return new
    }
#endif

    public func page(kind: CurriculumKind, after: String?, timeout: TimeInterval) async throws -> Data {
#if os(iOS) || os(macOS)
        var request = try Self.request(kind: kind, after: after)
        guard timeout > 0 else { throw PublicCurriculumError.unavailable }
        request.timeoutInterval = min(timeout, 12)
        try Task.checkCancellation()
        let session = session()
        // A slow trickle can reset URLRequest's idle timer. A continuous timer
        // also cancels a transfer approaching the end of the shared budget.
        let activeRequest = request
        return try await withThrowingTaskGroup(of: Data.self) { tasks in
            defer { tasks.cancelAll() }
            tasks.addTask { try await Self.fetch(activeRequest, on: session) }
            tasks.addTask {
                try await Task.sleep(for: .seconds(activeRequest.timeoutInterval))
                throw PublicCurriculumError.unavailable
            }
            guard let result = try await tasks.next() else { throw PublicCurriculumError.unavailable }
            return result
        }
#else
        throw PublicCurriculumError.unavailable
#endif
    }

#if os(iOS) || os(macOS)
    private static func fetch(_ request: URLRequest, on session: URLSession) async throws -> Data {
        try Task.checkCancellation()
        let (bytes, response) = try await session.bytes(for: request)
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse else { throw PublicCurriculumError.unavailable }
        try Self.validate(http, request: request)
        var buffer = [UInt8]()
        let declared = http.expectedContentLength
        buffer.reserveCapacity(declared > 0 ? Int(min(declared, Int64(PublicCurriculum.pageLimit))) : 64 * 1024)
        for try await byte in bytes {
            guard buffer.count < PublicCurriculum.pageLimit else { throw PublicCurriculumError.overLimit }
            buffer.append(byte)
            if buffer.count & 0xFFFF == 0 { try Task.checkCancellation() }
        }
        try Task.checkCancellation()
        return Data(buffer)
    }
#endif
}


// Only the preference is durable. No downloaded rows or network state are stored.
@MainActor
public struct DevicePublicSourcePreference: PublicSourcePreferenceStore {
    private let defaults: UserDefaults?
    private static let key = "speakly.publicLessonSource.v1"

    public init(defaults: UserDefaults? = .standard) { self.defaults = defaults }

    public func read() -> PublicLessonSource {
        PublicLessonSource(rawValue: defaults?.string(forKey: Self.key) ?? "") ?? .bundled
    }

    public func write(_ source: PublicLessonSource) {
        defaults?.set(source.rawValue, forKey: Self.key)
    }
}
