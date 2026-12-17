import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SpeaklyCore

#if os(iOS) || os(macOS)
private final class PublicLessonRestrictions: NSObject, URLSessionTaskDelegate {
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
public struct DevicePublicCurriculum: PublicCurriculumTransport {
    public init() {}

    static func request(kind: CurriculumKind, after: String?) throws -> URLRequest {
        guard CurriculumKind.readable.contains(kind) else { throw PublicCurriculumError.unsupported }
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = "speakly-redesign.vigilanthibiscus32.chatgpt.site"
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

    public func page(kind: CurriculumKind, after: String?) async throws -> Data {
#if os(iOS) || os(macOS)
        let request = try Self.request(kind: kind, after: after)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = request.timeoutInterval
        configuration.timeoutIntervalForResource = request.timeoutInterval
        try Task.checkCancellation()
        let session = URLSession(configuration: configuration, delegate: PublicLessonRestrictions(),
                                 delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw PublicCurriculumError.unavailable }
        try Self.validate(http, request: request)
        var data = Data()
        for try await byte in bytes {
            if data.count % 4_096 == 0 { try Task.checkCancellation() }
            guard data.count < PublicCurriculum.pageLimit else { throw PublicCurriculumError.overLimit }
            data.append(byte)
        }
        try Task.checkCancellation()
        return data
#else
        throw PublicCurriculumError.unavailable
#endif
    }
}
