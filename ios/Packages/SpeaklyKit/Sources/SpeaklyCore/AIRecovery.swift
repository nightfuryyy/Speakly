import Foundation

public extension AIFailure {
    func mayRecoverRecording(for provider: AIVendor) -> Bool {
        switch kind {
        case .timeout, .network: return true
        case .region: return provider == .gemini && (status == 400 || status == 403)
        case .quota, .unavailable: return [408, 429, 500, 502, 503, 504].contains(status ?? 0)
        default: return false
        }
    }

    func withWait(_ seconds: Int) -> AIFailure {
        AIFailure(kind, status: status, retrySeconds: max(1, seconds), scope: scope)
    }
}

/// Injected in tests. A wait is cancellable and never defines authorization.
public protocol AITime: Sendable {
    func now() -> Date
    /// Independent of wall-clock corrections. Only differences are meaningful.
    func monotonicSeconds() -> TimeInterval
    func sleep(milliseconds: Int) async throws
}

public struct SystemAITime: AITime {
    private let origin = ContinuousClock.now
    public init() {}
    public func monotonicSeconds() -> TimeInterval {
        let parts = origin.duration(to: ContinuousClock.now).components
        return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
    }
    public func now() -> Date { Date() }
    public func sleep(milliseconds: Int) async throws {
        try await Task.sleep(for: .milliseconds(milliseconds))
    }
}

/// A single ceiling across preparation, transcription, feedback, retries and
/// waits, even when the user changes the system time. HTTP-date parsing and
/// provider cooldowns still use the wall clock separately.
public struct AIRecordingBudget: Sendable {
    private let clock: any AITime
    private let end: TimeInterval

    public init(clock: any AITime) {
        self.clock = clock
        end = clock.monotonicSeconds() + 120
    }

    @discardableResult
    public func remaining() throws -> TimeInterval {
        let seconds = end - clock.monotonicSeconds()
        guard seconds.isFinite, seconds > 0 else { throw AIFailure(.timeout) }
        return seconds
    }
}

/// The stage contract exposes only what is needed. A completed transcript
/// survives provider changes. A recovery feedback request cannot contain audio.
public enum RecordingStep: Sendable, Equatable {
    case transcribe
    case feedback(transcript: String, attachAudio: Bool)
}

public struct RecordingTurn: Sendable, Equatable {
    public let number: Int
    public let provider: AIVendor
    public let step: RecordingStep
}

public struct RecordingReview: Sendable {
    public let textOnly: Bool
    public let provider: AIVendor
    public let transcript: String
    public let feedback: String
}

/// Policy only; the caller owns the recording and binds one credential per
/// provider. Enabling text fallback is NOT authorization to share a recording.
/// The independent recording grant covers that review, including the transcript
/// and context explicitly disclosed in the recording opt-in.
public enum AIRecordingRetry {
    public static func run(
        recordingConsent: Bool, transcript: String = "", clock: any AITime = SystemAITime(),
        budget: AIRecordingBudget? = nil,
        validate: @Sendable () async throws -> Void,
        send: @Sendable (RecordingTurn) async throws -> String
    ) async throws -> RecordingReview {
        let providers: [AIVendor] = recordingConsent ? [.gemini, .groq, .groq, .gemini] : [.gemini]
        let limit = budget ?? AIRecordingBudget(clock: clock)
        var hold = [AIVendor: (until: TimeInterval, failure: AIFailure)]()
        var spoken = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard spoken.utf8.count <= 32_000 else { throw AIFailure(.schema) }
        for (index, provider) in providers.enumerated() {
            try Task.checkCancellation()
            try await validate()
            try limit.remaining()
            if let pause = hold[provider] {
                while pause.until > clock.monotonicSeconds() {
                    let left = pause.until - clock.monotonicSeconds()
                    guard left <= 120, left < (try limit.remaining()) else {
                        throw pause.failure.withWait(Int(ceil(left)))
                    }
                    try await clock.sleep(milliseconds: max(1, Int(ceil(left * 1_000))))
                    try Task.checkCancellation()
                    try await validate()
                }
            }
            let number = index + 1
            let neededTranscript = spoken.isEmpty
            do {
                if neededTranscript {
                    try await validate()
                    try Task.checkCancellation()
                    try limit.remaining()
                    let result = try await send(RecordingTurn(number: number, provider: provider, step: .transcribe))
                    try Task.checkCancellation()
                    try await validate()
                    spoken = result.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !spoken.isEmpty && spoken.utf8.count <= 32_000 else { throw AIFailure(.schema) }
                }
                let attach = provider == .gemini && (index == 0 || neededTranscript)
                let step = RecordingStep.feedback(transcript: spoken, attachAudio: attach)
                try await validate()
                try Task.checkCancellation()
                try limit.remaining()
                let feedback = try await send(RecordingTurn(number: number, provider: provider, step: step))
                try Task.checkCancellation()
                try await validate()
                try limit.remaining()
                guard !feedback.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw AIFailure(.schema)
                }
                return RecordingReview(textOnly: !attach, provider: provider, transcript: spoken, feedback: feedback)
            } catch let error as AIFailure {
                try Task.checkCancellation()
                try await validate()
                guard number < providers.count, error.mayRecoverRecording(for: provider) else { throw error }
                let minimum = number == 2 ? 5 : 0
                let delay = min(31_536_000, max(minimum, error.retrySeconds ?? 0))
                // Do not disclose to a second provider if the requested wait
                // cannot fit in the budget for this single approved review.
                guard Double(delay) < (try limit.remaining()) else { throw error.withWait(delay) }
                hold[provider] = (clock.monotonicSeconds() + Double(delay), error)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                throw AIFailure(.unavailable)
            }
        }
        throw AIFailure(.unavailable)
    }
}

/// Group cooldowns survive provider switches, key deletion and reordering.
/// Buckets never contain the key, raw request, transcript, or response.
public struct AICooldowns: Sendable {
    public enum Bucket: Hashable, Sendable {
        case all(String)
        case group(String)
        case model(String, String)
        case slot(String, String, Int)
    }
    private struct Hold: Sendable {
        let until: Date
        let failure: AIFailure
    }
    private var blocked = [Bucket: Hold]()
    public init() {}

    public mutating func block(_ bucket: Bucket, failure: AIFailure, now: Date) {
        guard let seconds = failure.retrySeconds, seconds > 0 else { return }
        let until = now.addingTimeInterval(Double(min(seconds, 31_536_000)))
        if let old = blocked[bucket], old.until >= until { return }
        blocked[bucket] = Hold(until: until, failure: failure)
    }

    public mutating func invalidateOrder(origin: String, now: Date) {
        for (bucket, value) in blocked {
            guard case .slot(let host, let model, _) = bucket, host == origin else { continue }
            blocked[bucket] = nil
            let destination: Bucket = model.isEmpty ? .group(origin) : .model(origin, model)
            if value.until > now && (blocked[destination]?.until ?? .distantPast) < value.until {
                blocked[destination] = value
            }
        }
    }

    public mutating func blocked(origin: String, model: String, slot: Int, now: Date) -> AIFailure? {
        blocked = blocked.filter { $0.value.until > now }
        let ids: [Bucket] = [.all(origin), .group(origin), .model(origin, model),
                             .slot(origin, "", slot), .slot(origin, model, slot)]
        guard let hit = ids.compactMap({ blocked[$0] }).max(by: { $0.until < $1.until }) else { return nil }
        return hit.failure.withWait(Int(ceil(hit.until.timeIntervalSince(now))))
    }
}
