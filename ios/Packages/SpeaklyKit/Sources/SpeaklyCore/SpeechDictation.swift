/// Speech-to-text for typed fields such as the assistant's question. Implementations
/// recognise on the device only and never send audio; the text is a draft to edit.
@MainActor
public protocol SpeechDictation: AnyObject, Sendable {
    /// Streams the growing transcript until `stop()`, a 60-second limit or an error.
    func start(onText: @escaping @MainActor (String) -> Void, onEnd: @escaping @MainActor () -> Void) async throws
    func stop()
}

public enum SpeechDictationError: Error, Sendable, Equatable {
    case permission, unavailable
}
