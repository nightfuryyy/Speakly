import Foundation
import SpeaklyCore
#if os(iOS)
import AVFoundation
#endif

enum AISpeechService {
    static let google = "https://generativelanguage.googleapis.com/v1beta/interactions"
    static let groq = "https://api.groq.com/openai/v1/audio/speech"
    static let maxWire = 8 * 1024 * 1024
    static let maxAudio = 6 * 1024 * 1024

    static func body(_ text: String, voice: AIVoice) throws -> Data {
        guard voice.accepts(text) else { throw AIFailure(.schema) }
        if voice.vendor == .groq {
            return try JSONSerialization.data(withJSONObject: [
                "model": voice.model, "input": text, "voice": voice.rawValue, "response_format": "wav"
            ])
        }
        let note = ["type": "speech_metadata", "style": "Natural clear American English, conversational pace."]
        let part: [String: Any] = ["type": "text", "text": text, "annotations": [note]]
        let input: [String: Any] = ["type": "user_input", "content": [part]]
        let payload: [String: Any] = [
            "model": voice.model, "store": false, "input": [input],
            "response_format": ["type": "audio"],
            "generation_config": ["speech_config": [["voice": voice.rawValue]]]
        ]
        return try JSONSerialization.data(withJSONObject: payload)
    }

    static func decode(_ raw: Data, voice: AIVoice) throws -> Data {
        guard raw.count <= maxWire else { throw AIFailure(.audio) }
        if voice.vendor == .groq { return try validatedPCM(raw) }
        guard let root = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] else {
            throw AIFailure(.audio)
        }
        let steps = root["steps"] as? [[String: Any]] ?? []
        guard steps.count <= 256 else { throw AIFailure(.audio) }
        for step in steps {
            let content = step["content"] as? [[String: Any]] ?? []
            guard content.count <= 256 else { throw AIFailure(.audio) }
            for part in content where part["type"] as? String == "audio" {
                if let encoded = part["data"] as? String, let bytes = Data(base64Encoded: encoded) {
                    return try validatedPCM(bytes)
                }
            }
        }
        guard let output = root["output_audio"] as? [String: Any], let encoded = output["data"] as? String,
              let bytes = Data(base64Encoded: encoded) else { throw AIFailure(.audio) }
        return try validatedPCM(bytes)
    }

    /// Reject truncated, compressed, unreasonably long or ambiguous input
    /// before asking the platform to decode a provider-supplied file.
    static func validatedPCM(_ data: Data) throws -> Data {
        guard (45...maxAudio).contains(data.count) else { throw AIFailure(.audio) }
        let bytes = Array(data)
        func tag(_ offset: Int, _ text: String) -> Bool {
            bytes[offset..<(offset + 4)].elementsEqual(text.utf8)
        }
        func u16(_ i: Int) -> Int { Int(bytes[i]) | Int(bytes[i + 1]) << 8 }
        func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }
        guard tag(0, "RIFF"), tag(8, "WAVE"), u32(4) == bytes.count - 8 else { throw AIFailure(.audio) }
        var offset = 12
        var rate = 0
        var stride = 0
        var payload = 0
        var chunks = 0
        while offset + 8 <= bytes.count {
            let length = u32(offset + 4)
            let body = offset + 8
            chunks += 1
            guard chunks <= 64 && length <= bytes.count - body else { throw AIFailure(.audio) }
            if tag(offset, "fmt ") {
                guard rate == 0, length >= 16, u16(body) == 1, (1...2).contains(u16(body + 2)),
                      (8_000...48_000).contains(u32(body + 4)), u16(body + 14) == 16 else {
                    throw AIFailure(.audio)
                }
                rate = u32(body + 4)
                stride = u16(body + 2) * 2
                guard u16(body + 12) == stride, u32(body + 8) == rate * stride else { throw AIFailure(.audio) }
            } else if tag(offset, "data") {
                guard payload == 0, stride > 0, length > 0, length % stride == 0,
                      length <= 120 * rate * stride else { throw AIFailure(.audio) }
                payload = length
            }
            offset = body + length + (length % 2)
        }
        guard payload > 0, offset == bytes.count else { throw AIFailure(.audio) }
        return data
    }
}

protocol AIVoicePlayer: Sendable {
    @MainActor func play(_ bytes: Data) async throws
}

#if os(iOS)
struct DeviceVoicePlayer: AIVoicePlayer {
    @MainActor private static var active: UUID?

    @MainActor func play(_ bytes: Data) async throws {
        try Task.checkCancellation()
        let id = UUID()
        let session = AVAudioSession.sharedInstance()
        let audio = try AVAudioPlayer(data: bytes)
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        Self.active = id
        defer {
            audio.stop()
            if Self.active == id {
                Self.active = nil
                try? session.setActive(false, options: .notifyOthersOnDeactivation)
            }
        }
        try Task.checkCancellation()
        guard audio.prepareToPlay(), audio.play() else { throw AIFailure(.audio) }
        let clock = ContinuousClock()
        let timeout = clock.now.advanced(by: .seconds(125))
        while audio.isPlaying {
            try await Task.sleep(for: .milliseconds(50))
            guard Self.active == id, clock.now < timeout else { throw AIFailure(.audio) }
        }
        try Task.checkCancellation()
    }
}
#endif
