import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SpeaklyCore

enum LiveWire {
    static let model = "gemini-transcribe-live-1"
    static let tokenRoute = "https://generativelanguage.googleapis.com/v1beta/auth_tokens"
    static let socketRoute = "wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1beta.GenerativeService.BidiGenerateContentConstrained"
    static let maxReply = 65_536
    private static var setup: [String: Any] {
        [
            "model": "models/" + model,
            "generationConfig": ["responseModalities": ["TEXT"]],
            "inputAudioTranscription": ["languageCodes": ["en-US"]]
        ]
    }

    static func provision(_ credential: AICredential) throws -> URLRequest {
        guard let endpoint = URL(string: tokenRoute), endpoint.host == credential.origin,
              AITarget.isAllowedURL(endpoint), AIContract.accepts(credential.secret.raw, vendor: .gemini)
        else { throw AIFailure(.key) }
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 13)
        request.httpMethod = "POST"
        request.httpShouldHandleCookies = false
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(credential.secret.raw, forHTTPHeaderField: "x-goog-api-key")
        let value: [String: Any] = ["uses": 1, "bidiGenerateContentSetup": setup]
        request.httpBody = try JSONSerialization.data(withJSONObject: value)
        return request
    }

    static func ticket(_ data: Data, rejecting keys: [AISecret]) throws -> AISecret {
        guard data.count <= 16_384,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["liveTicket"] == nil, json["error"] == nil,
              let name = json["name"] as? String, validName(name),
              !keys.contains(where: { name.contains($0.raw) })
        else { throw AIFailure(.schema) }
        return AISecret(name)
    }

    private static func validName(_ text: String) -> Bool {
        text.utf8.count <= 8_192 &&
            text.range(of: #"^auth_tokens/[A-Za-z0-9._/+=-]{1,8180}\z"#, options: .regularExpression) != nil
    }

    /// Unlike a browser WebSocket, URLSession accepts an HTTP header.
    /// Never put either the ephemeral token or a durable key in the URL.
    /// Fail closed if this handshake isn't accepted; no relay or query retry.
    static func connect(_ ticket: AISecret) throws -> URLRequest {
        guard validName(ticket.raw), let endpoint = URL(string: socketRoute),
              endpoint.scheme == "wss", endpoint.query == nil, endpoint.fragment == nil,
              endpoint.host == "generativelanguage.googleapis.com" else { throw AIFailure(.permission) }
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 13)
        request.httpShouldHandleCookies = false
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        request.setValue("Token " + ticket.raw, forHTTPHeaderField: "Authorization")
        return request
    }

    static func hello() throws -> Data { try JSONSerialization.data(withJSONObject: ["setup": setup]) }

    static func packet(_ pcm: Data) throws -> Data {
        guard (2...LiveInput.maximumFrameBytes).contains(pcm.count), pcm.count.isMultiple(of: 2) else {
            throw AIFailure(.audio)
        }
        let audio = ["mimeType": "audio/pcm;rate=16000", "data": pcm.base64EncodedString()]
        let data = try JSONSerialization.data(withJSONObject: ["realtimeInput": ["audio": audio]],
                                              options: [.withoutEscapingSlashes])
        guard data.count <= LiveInput.budget(pcm.count) else { throw AIFailure(.audio) }
        return data
    }

    static func end() throws -> Data {
        try JSONSerialization.data(withJSONObject: ["realtimeInput": ["audioStreamEnd": true]])
    }

    static func event(_ bytes: Data) throws -> [String: Any] {
        guard !bytes.isEmpty, bytes.count <= maxReply,
              let json = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any]
        else { throw AIFailure(.schema) }
        if json["error"] != nil || json["goAway"] != nil { throw AIFailure(.unavailable) }
        return json
    }

    static func checkReady(_ data: Data) throws {
        let json = try event(data)
        guard json["setupComplete"] is [String: Any] || json["setupComplete"] as? Bool == true,
              json["serverContent"] == nil else { throw AIFailure(.schema) }
    }
}

struct LiveTranscript: Sendable {
    private(set) var committed = ""
    private(set) var interim = ""
    var stable: Bool { !committed.isEmpty && interim.isEmpty }

    mutating func accept(_ bytes: Data, rejecting ticket: AISecret) throws -> Bool {
        let json = try LiveWire.event(bytes)
        guard json["setupComplete"] == nil else { throw AIFailure(.schema) }
        guard let raw = json["serverContent"] else { return false }
        guard let content = raw as? [String: Any] else { throw AIFailure(.schema) }
        func read(_ field: String) throws -> String? {
            guard let value = content[field] else { return nil }
            guard let body = value as? [String: Any], let text = body["text"] as? String,
                  text.utf16.count <= 8_000,
                  text.unicodeScalars.allSatisfy({ scalar in
                      let kind = scalar.properties.generalCategory
                      return kind != .format && (kind != .control || scalar == "\n" || scalar == "\t" || scalar == "\r")
                  })
            else { throw AIFailure(.schema) }
            let result = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return result.isEmpty ? nil : result
        }
        let final = try read("inputTranscription")
        let draft = try read("interimInputTranscription")
        guard final != nil || draft != nil else { return false }
        if let final {
            committed = committed.isEmpty ? final : committed + " " + final
            interim = ""
        }
        if let draft { interim = draft }
        let combined = committed + " " + interim
        guard combined.utf16.count <= 8_001, !combined.contains(ticket.raw), !combined.contains("auth_tokens/")
        else { throw AIFailure(.schema) }
        return true
    }
}
