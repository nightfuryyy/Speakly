import Foundation

public enum LiveExercise: Sendable {
    case sentence, reading, interview
    public var seconds: Int { self == .sentence ? 45 : 90 }
}

public enum LiveProgress: Sendable, Equatable {
    case listening
    case transcript(final: String, draft: String)
    case finishing
}

public protocol LiveTranscriptionClient: AIClient {
    /// The mandatory gate must remain true for the same take, active scene,
    /// microphone grant, and input route. False cancels, never auto-resumes.
    func transcribeLive(_ input: LiveInput,
                        permitted: @escaping @Sendable () async -> Bool,
                        update: @escaping @Sendable (LiveProgress) async -> Void) async throws -> String
}

/// Single-use, push from one serial conversion worker using await. Never spawn
/// a task per audio tap: that would make the actor's mailbox the real queue.
/// Accepts only 16 kHz mono signed little-endian PCM, not files or WAV frames.
public actor LiveInput {
    public nonisolated let revision: UInt64
    public nonisolated let seconds: Int
    public static let maximumWireBytes = 1_048_576
    public static let maximumFrameBytes = 6_400   // 200 ms
    private var pending = [Data?]()
    private var head = 0
    private var inFlight = 0
    private var acceptedBytes = 0
    private var wake: CheckedContinuation<Void, Never>?
    private var cancelOperation: (@Sendable () -> Void)?
    private var claimed = false
    private var ready = false
    private var ended = false
    private var closed = false
    package private(set) var failure: AIFailure?
    package private(set) var reservedBytes = 0
    package var hasFinishedInput: Bool { ended && head == pending.count && inFlight == 0 }

    public init?(state: AIState, confirmedLiveSending: Bool, exercise: LiveExercise) {
        guard confirmedLiveSending, state.ready, state.primary == .gemini else { return nil }
        revision = state.revision
        seconds = exercise.seconds
    }

    package func claim(cancel: @escaping @Sendable () -> Void) throws {
        guard !claimed, !closed, !ended else { throw AIFailure(.permission) }
        claimed = true
        cancelOperation = cancel
    }

    package func activate() throws {
        try validate()
        guard !ready, !ended else { throw AIFailure(.cancelled) }
        ready = true
    }

    package func validate() throws {
        if let failure { throw failure }
        guard claimed, !closed, !Task.isCancelled else { throw AIFailure(.cancelled) }
    }

    /// Count the actual base64 expansion plus an upper bound for the
    /// unescaped JSON envelope. Keep a frame reserved until send completes.
    package static func budget(_ count: Int) -> Int { 4 * ((count + 2) / 3) + 128 }

    public func appendPCM(_ data: Data, sampleRate: Int, channels: Int) throws {
        try validate()
        guard ready, !ended else { throw AIFailure(.cancelled) }
        guard sampleRate == 16_000, channels == 1,
              (2...Self.maximumFrameBytes).contains(data.count), data.count.isMultiple(of: 2),
              acceptedBytes + data.count <= seconds * 32_000,
              !data.prefix(4).elementsEqual("RIFF".utf8)
        else { throw fail(AIFailure(.audio)) }
        let bytes = Self.budget(data.count)
        guard reservedBytes + bytes <= Self.maximumWireBytes, pending.count - head < 512
        else { throw fail(AIFailure(.network)) }
        // Copy just the frame, not a potentially large Data slice's backing store.
        pending.append(Data(Array(data)))
        acceptedBytes += data.count
        reservedBytes += bytes
        signal()
    }

    /// Stop the local producer first. The sender drains the accepted frames
    /// and sends exactly one stream-end event, never another recording.
    public func finish() throws {
        try validate()
        guard ready, acceptedBytes > 0 else { throw fail(AIFailure(.audio)) }
        ended = true
        signal()
    }

    /// Navigation, new take, permission revocation, interruption, scene change:
    /// drop pending data and cancel the associated operation, even at setup.
    public func abort() { if !closed { _ = fail(AIFailure(.cancelled)) } }

    package func next() async throws -> Data? {
        try validate()
        guard inFlight == 0, wake == nil else { throw AIFailure(.settings) }
        while head == pending.count && !ended {
            await withTaskCancellationHandler {
                await withCheckedContinuation { continuation in
                    if Task.isCancelled || closed || ended || head != pending.count { continuation.resume() }
                    else { wake = continuation }
                }
            } onCancel: { Task { await self.signal() } }
            try validate()
        }
        guard head < pending.count, let frame = pending[head] else { return nil }
        inFlight = Self.budget(frame.count)
        pending[head] = nil
        head += 1
        if head >= 32 && head * 2 >= pending.count { pending.removeFirst(head); head = 0 }
        return frame
    }

    package func acknowledge() throws {
        try validate()
        guard inFlight > 0 else { throw AIFailure(.settings) }
        reservedBytes -= inFlight
        inFlight = 0
    }

    package func shutdown() {
        closed = true
        cancelOperation = nil
        pending.removeAll()
        head = 0
        inFlight = 0
        reservedBytes = 0
        signal()
    }

    private func signal() {
        let continuation = wake
        wake = nil
        continuation?.resume()
    }

    private func fail(_ reason: AIFailure) -> AIFailure {
        let cancel = cancelOperation
        failure = reason
        shutdown()
        cancel?()
        return reason
    }
}
