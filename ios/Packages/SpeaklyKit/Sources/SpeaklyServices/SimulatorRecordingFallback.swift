#if DEBUG && targetEnvironment(simulator) && !INSTALL_A
import Foundation
import SpeaklyCore

/// The real approval, request construction, retry budget, clock, cooldowns
/// and response parser are exercised. No system key store or network client
/// exists in this fixture. It has no API to accept caller-supplied keys.
public actor SimulatorRecordingFallback: CloudReviewClient {
    private let ready: Task<PersonalAI, any Error>

    public static func make(_ args: [String]) -> SimulatorRecordingFallback? {
        guard args.contains("-uiTesting"), args.contains("-mockRecording"),
              args.contains("-exerciseAudioRecovery"), !args.contains("-mockStudio"),
              let i = args.firstIndex(of: "-fixtureRun"), args.indices.contains(i + 1),
              UUID(uuidString: args[i + 1]) != nil else { return nil }
        return SimulatorRecordingFallback()
    }

    private init() {
        ready = Task {
            let client = PersonalAI(transport: FallbackSequence())
            var state = await client.snapshot()
            let config: [AIChange] = [
                .add(vendor: .gemini, secret: AISecret("AQ." + "fixtureOnly"),
                     confirmed: true, base: "", model: ""),
                .add(vendor: .groq, secret: AISecret("gsk_" + "fixtureOnly"),
                     confirmed: true, base: "", model: ""),
                .primary(.gemini), .enabled(true), .recordingFallback(true)
            ]
            for setting in config {
                state = try await client.apply(setting, revision: state.revision)
            }
            return client
        }
    }

    public func snapshot() async -> AIState {
        guard let client = try? await ready.value else { return AIState() }
        return await client.snapshot()
    }

    public func reviewRecording(audio: Data, target: String, english: Bool, approval: CloudApproval,
                                update: @escaping @Sendable (CloudStage) -> Void) async throws -> CloudFeedback {
        let client = try await ready.value
        let current = await client.snapshot()
        guard approval.valid(in: current), approval.allowGroq else { throw AIFailure(.permission) }
        return try await client.reviewRecording(audio: audio, target: target, english: english,
                                                approval: approval, update: update)
    }

    public func cancel() async {
        guard let client = try? await ready.value else { return }
        await client.cancel()
    }

    public func apply(_ change: AIChange, revision: UInt64) throws -> AIState { throw AIFailure(.permission) }
    public func probe(revision: UInt64) throws { throw AIFailure(.permission) }
    public func listModels(revision: UInt64) throws -> [String] { throw AIFailure(.permission) }
    public func generate(system: String, user: String, revision: UInt64) throws -> AITextResult {
        throw AIFailure(.permission)
    }
}

/// Four provider turns, five synthetic HTTP responses. A transcript may
/// only be sent as text on later turns. Never retain a request or its data.
private actor FallbackSequence: AIHTTPTransport {
    private var requests = 0
    private var limited: ContinuousClock.Instant?

    func send(_ request: URLRequest) async throws -> AIHTTPReply {
        try Task.checkCancellation()
        requests += 1
        guard request.httpMethod == "POST", request.url?.scheme == "https",
              let body = request.httpBody else { throw AIFailure(.schema) }
        let raw = String(decoding: body, as: UTF8.self)
        let transcript = "Test fallback sample."
        let hasTranscript = raw.contains(transcript)
        let hasAudio = raw.contains("mime_type") || raw.contains("inlineData") || raw.contains("recording.wav")
        let google = request.url?.host == "generativelanguage.googleapis.com"
        let groq = request.url?.host == "api.groq.com"
        guard (requests == 1 ? !hasTranscript : hasTranscript),
              (requests <= 2 ? hasAudio : !hasAudio) else { throw AIFailure(.schema) }
        switch requests {
        case 1 where google && raw.contains("gemini-transcribe-1"):
            return AIHTTPReply(status: 200, data: try JSONEncoder().encode(["output_text": transcript]))
        case 2 where google:
            return AIHTTPReply(status: 503, data: Data())
        case 3 where groq:
            limited = .now
            return AIHTTPReply(status: 429, data: Data(), retryAfter: "6")
        case 4 where groq:
            guard let limited, limited.duration(to: .now) >= .seconds(6) else { throw AIFailure(.schema) }
            return AIHTTPReply(status: 503, data: Data())
        case 5 where google:
            let receipt = #"{"meaning":"Verified fallback receipt","usage":"","pronunciation":"Do not reveal this diagnosis"}"#
            let json: [String: Any] = ["candidates": [["content": ["parts": [["text": receipt]]]]]]
            return AIHTTPReply(status: 200, data: try JSONSerialization.data(withJSONObject: json))
        default:
            throw AIFailure(.schema)
        }
    }
}
#endif
