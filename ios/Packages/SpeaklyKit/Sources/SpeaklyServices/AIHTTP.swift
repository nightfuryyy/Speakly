import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SpeaklyCore

struct AIHTTPReply: Sendable {
    let status: Int
    let data: Data
    var retryAfter: String?
}

protocol AIHTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> AIHTTPReply
}

#if os(iOS)
/// No redirect, redirect-origin guessing, shared cookies, cache, credentials or disk sessions.
private final class DirectRestrictions: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

struct DirectAITransport: AIHTTPTransport {
    var managedOnly = false
    func send(_ request: URLRequest) async throws -> AIHTTPReply {
        guard let url = request.url, url.scheme == "https", url.user == nil, url.password == nil,
              url.port == nil, url.fragment == nil,
              managedOnly ? ManagedTextChannel.isAllowedURL(url) : AITarget.isAllowedURL(url)
        else { throw AIFailure(.settings) }
        try Task.checkCancellation()
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        // Each request sets its own budget (text 45 s, audio 50 s, video captions 90 s).
        config.timeoutIntervalForResource = min(95, request.timeoutInterval)
        let client = URLSession(configuration: config, delegate: DirectRestrictions(), delegateQueue: nil)
        defer { client.invalidateAndCancel() }
        try Task.checkCancellation()
        let (bytes, response) = try await client.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.url == url,
              !(300..<400).contains(http.statusCode) else { throw AIFailure(.redirect) }
        let speech = [AISpeechService.google, AISpeechService.groq].contains(url.absoluteString)
        let maxBytes = speech && (200..<300).contains(http.statusCode) ? AISpeechService.maxWire : 512 * 1024
        guard http.expectedContentLength <= Int64(maxBytes) else { throw AIFailure(.schema) }
        // Collect into a buffer sized from the declared length (bounded by the cap), not
        // a Data grown byte by byte. The cap is still enforced while the bytes arrive.
        var buffer = [UInt8]()
        let declared = http.expectedContentLength
        buffer.reserveCapacity(declared > 0 ? Int(min(declared, Int64(maxBytes))) : 64 * 1024)
        for try await byte in bytes {
            guard buffer.count < maxBytes else { throw AIFailure(.schema) }
            buffer.append(byte)
            if buffer.count & 0xFFFF == 0 { try Task.checkCancellation() }
        }
        try Task.checkCancellation()
        let result = Data(buffer)
        return AIHTTPReply(status: http.statusCode, data: result,
                           retryAfter: http.value(forHTTPHeaderField: "Retry-After"))
    }
}
#endif

struct AITarget: Sendable {
    let vendor: AIVendor
    let base: String
    let origin: String
    let model: String

    init(vendor: AIVendor, state: AIState, override model: String? = nil, speech: AIVoice? = nil,
         sample: Bool = false) throws {
        self.vendor = vendor
        if let speech {
            // Lesson samples may use either key; reading other text needs its own permission.
            let allowed = sample ? state.sampleVoices.contains(speech) : state.voice == speech && state.primary == vendor
            guard speech.vendor == vendor && allowed && model == nil else {
                throw AIFailure(.permission)
            }
        }
        self.model = speech?.model ?? model ?? state.model(for: vendor)
        switch vendor {
        case .gemini:
            guard speech != nil || AIContract.gemini.contains(self.model) else { throw AIFailure(.model) }
            base = AIContract.geminiOrigin + "/v1beta"
        case .groq:
            guard speech != nil || self.model == AIContract.groq else { throw AIFailure(.model) }
            base = AIContract.presets[1].1
        case .router:
            guard self.model == AIContract.router else { throw AIFailure(.model) }
            base = AIContract.presets[0].1
        case .compatible:
            guard let endpoint = AIContract.compatibleBase(state.compatibleBase),
                  AIContract.validModel(self.model) else { throw AIFailure(.settings) }
            base = endpoint
        }
        guard let host = URL(string: base)?.host else { throw AIFailure(.settings) }
        origin = host
    }

    static func isAllowedURL(_ url: URL) -> Bool {
        if [AISpeechService.google, AISpeechService.groq, CloudWire.groqASR, LiveWire.tokenRoute].contains(url.absoluteString) { return true }
        let google = AIContract.geminiOrigin + "/v1beta/models"
        if url.absoluteString.hasPrefix(google + "?") {
            guard let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
                  query.first == URLQueryItem(name: "pageSize", value: "1000"),
                  query.count <= 2 else { return false }
            return query.count == 1 || query[1].name == "pageToken"
        }
        if AIContract.gemini.contains(where: { url.absoluteString == google + "/" + $0 + ":generateContent" }) {
            return true
        }
        return AIContract.presets.contains { url.absoluteString == $0.1 + "/chat/completions" }
    }
}

enum AIWireAction: Sendable {
    case probe
    case list(token: String?)
    case generate(String)
    case speech(AIVoice, String)
    /// Gemini only: captions for one public YouTube excerpt. Carries no learner text.
    case video(url: String, start: Int)

    var voice: AIVoice? {
        if case .speech(let voice, _) = self { return voice }
        return nil
    }

    var isGeneration: Bool {
        if case .generate = self { return true }
        if case .video = self { return true }
        return false
    }

    /// Video understanding takes longer than a text reply.
    var timeLimit: TimeInterval {
        if case .video = self { return 90 }
        return 45
    }
}

struct AICredential: Sendable {
    let origin: String
    let secret: AISecret

    func request(target: AITarget, action: AIWireAction, seconds: TimeInterval) throws -> URLRequest {
        guard origin == target.origin,
              AIContract.accepts(secret.raw, vendor: target.vendor, base: target.base)
        else { throw AIFailure(.key) }
        let url: URL?
        var body: Data?
        switch action {
        case .list(let token):
            guard target.vendor == .gemini else { throw AIFailure(.settings) }
            var components = URLComponents(string: target.base + "/models")
            var query = [URLQueryItem(name: "pageSize", value: "1000")]
            if let token {
                guard token.utf8.count <= 2048, !token.contains(secret.raw),
                      token.range(of: #"^[a-zA-Z0-9._~+/=-]+$"#, options: .regularExpression) != nil
                else { throw AIFailure(.schema) }
                query.append(URLQueryItem(name: "pageToken", value: token))
            }
            components?.queryItems = query
            url = components?.url
        case .speech(let voice, let input):
            guard voice.vendor == target.vendor, voice.model == target.model,
                  !input.contains(secret.raw) else { throw AIFailure(.permission) }
            url = URL(string: voice.vendor == .gemini ? AISpeechService.google : AISpeechService.groq)
            body = try AISpeechService.body(input, voice: voice)
        case .video(let address, let start):
            guard target.vendor == .gemini, !address.contains(secret.raw),
                  address.hasPrefix("https://www.youtube.com/watch?v="), YouTubeAICaptions.validStart(start)
            else { throw AIFailure(.permission) }
            url = URL(string: target.base + "/models/" + target.model + ":generateContent")
            var config: [String: Any] = ["responseMimeType": "application/json", "temperature": 0.1]
            if target.model == "gemini-4-hydrogen" { config["thinkingConfig"] = ["thinkingLevel": "LOW"] }
            let clip: [String: Any] = [
                "fileData": ["fileUri": address],
                "videoMetadata": ["startOffset": "\(start)s", "endOffset": "\(start + YouTubeAICaptions.window)s"]
            ]
            let content: [String: Any] = ["role": "user", "parts": [clip, ["text": YouTubeAICaptions.prompt]]]
            body = try JSONSerialization.data(withJSONObject: ["contents": [content], "generationConfig": config])
        case .probe, .generate:
            let prompt: String
            if case .generate(let text) = action { prompt = text }
            else { prompt = "Reply only with the word Hello." }
            let model = target.model
            var value: [String: Any]
            if target.vendor == .gemini {
                url = URL(string: target.base + "/models/" + model + ":generateContent")
                var config: [String: Any] = [:]
                if action.isGeneration {
                    config["responseMimeType"] = "application/json"
                    if model == "gemini-4-hydrogen" { config["thinkingConfig"] = ["thinkingLevel": "LOW"] }
                } else {
                    config["maxOutputTokens"] = 128
                }
                let content: [String: Any] = ["role": "user", "parts": [["text": prompt]]]
                value = ["contents": [content], "generationConfig": config]
            } else {
                url = URL(string: target.base + "/chat/completions")
                value = ["model": model, "messages": [["role": "user", "content": prompt]]]
                if target.vendor == .groq && action.isGeneration {
                    value["response_format"] = ["type": "json_object"]
                    value["temperature"] = 0.25
                    value["reasoning_effort"] = "none"
                    value["max_completion_tokens"] = 2048
                }
            }
            body = try JSONSerialization.data(withJSONObject: value)
        }
        guard let url, url.host == origin, AITarget.isAllowedURL(url) else { throw AIFailure(.settings) }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: seconds)
        request.httpMethod = body == nil ? "GET" : "POST"
        request.httpShouldHandleCookies = false
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        if target.vendor == .gemini {
            request.setValue(secret.raw, forHTTPHeaderField: "x-goog-api-key")
        } else {
            request.setValue("Bearer " + secret.raw, forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        return request
    }
}

enum AIWireOutput: Sendable {
    case models([String], String?)
    case text(String)
    case audio(Data)

    static func read(_ raw: Data, target: AITarget, action: AIWireAction,
                     secrets: [AISecret]) throws -> AIWireOutput {
        if let voice = action.voice {
            guard voice.vendor == target.vendor, voice.model == target.model else { throw AIFailure(.permission) }
            return .audio(try AISpeechService.decode(raw, voice: voice))
        }
        guard raw.count <= 512 * 1024, let json = try? JSONSerialization.jsonObject(with: raw) as? [String: Any]
        else { throw AIFailure(.schema) }
        func containsSecret(_ text: String) -> Bool {
            secrets.contains { text.contains($0.raw) }
        }
        if case .list = action {
            guard let items = json["models"] as? [[String: Any]], items.count <= 1000 else {
                throw AIFailure(.schema)
            }
            let allowed = items.compactMap { item -> String? in
                guard let name = item["name"] as? String,
                      (item["supportedGenerationMethods"] as? [String])?.contains("generateContent") == true
                else { return nil }
                return AIContract.gemini.first { name == "models/" + $0 }
            }
            let next = json["nextPageToken"] as? String
            guard next.map({ !containsSecret($0) && $0.utf8.count <= 2048 }) != false else { throw AIFailure(.schema) }
            return .models(allowed, next == "" ? nil : next)
        }

        let output: String?
        if target.vendor == .gemini {
            let candidates = json["candidates"] as? [[String: Any]]
            let content = candidates?.first?["content"] as? [String: Any]
            let parts = content?["parts"] as? [[String: Any]]
            output = parts?.compactMap { part -> String? in
                if let _ = part["thought"], part["thought"] as? Bool != false { return nil }
                return part["text"] as? String
            }.joined()
        } else {
            let choices = json["choices"] as? [[String: Any]]
            let message = choices?.first?["message"] as? [String: Any]
            output = message?["content"] as? String
        }
        guard let text = output?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, text.utf8.count <= 128 * 1024, !containsSecret(text),
              text.unicodeScalars.contains(where: {
                  !CharacterSet.whitespacesAndNewlines.contains($0) && !CharacterSet.controlCharacters.contains($0)
              })
        else { throw AIFailure(.schema) }
        // Also reject a credential reflected as an escaped JSON key or value.
        if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end {
            let json = Data(text[start...end].utf8)
            guard let decoded = try? JSONSerialization.jsonObject(with: json) else { throw AIFailure(.schema) }
            var stack = [decoded]
            while let item = stack.popLast() {
                if let value = item as? String, containsSecret(value) { throw AIFailure(.schema) }
                if let value = item as? [String: Any] {
                    guard !value.keys.contains(where: containsSecret) else { throw AIFailure(.schema) }
                    stack.append(contentsOf: value.values)
                } else if let value = item as? [Any] {
                    stack.append(contentsOf: value)
                }
            }
        }
        return .text(text)
    }
}
