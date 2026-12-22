public enum DictationEvent: Equatable, Sendable {
    case partial(String)
    /// The recognizer finished, or the time limit was reached. May be empty.
    case final(String)
    /// A call, a device change or a media reset closed the microphone.
    case interrupted
    case cancelled
    /// The recognizer failed without hearing anything usable.
    case failed
}

/// Speech-to-text for typed fields such as the assistant's question. Implementations
/// recognise on the device only and never send audio; the text is a draft to edit.
@MainActor
public protocol SpeechDictation: AnyObject, Sendable {
    /// Streams the growing transcript, then exactly one event that is not `.partial`.
    func start(onEvent: @escaping @MainActor (DictationEvent) -> Void) async throws
    /// The learner tapped Stop: close the mic but keep the last words the recognizer is still finishing.
    func finish()
    /// Ends at once and drops any late text (sending, leaving the screen, an interruption).
    func stop()
}

public extension SpeechDictation {
    /// For fields that only need the text and do not care why it ended.
    func start(onText: @escaping @MainActor (String) -> Void, onEnd: @escaping @MainActor () -> Void) async throws {
        try await start(onEvent: { event in
            switch event {
            case .partial(let text): onText(text)
            case .final(let text):
                if !text.isEmpty { onText(text) }
                onEnd()
            case .interrupted, .cancelled, .failed: onEnd()
            }
        })
    }
}

public enum SpeechDictationError: Error, Sendable, Equatable {
    case permission, unavailable
}
