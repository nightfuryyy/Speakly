import Foundation
import SpeaklyCore

protocol LiveSocket: Actor {
    func open(_ ticket: AISecret) async throws
    func send(_ bytes: Data) async throws
    /// nil is a normal remote close only, never an interrupted connection.
    func receive() async throws -> Data?
    func close()
}

#if os(iOS)
import AVFoundation

private final class NoLiveRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// Created only from a foreground recording session with a microphone route.
/// UI must separately revoke the task on any route/scene/take transition.
@MainActor
struct DeviceLiveRoute: Sendable {
    private let inputID: String
    private let sampleRate: Double

    init() throws {
        let current = AVAudioSession.sharedInstance()
        guard AVAudioApplication.shared.recordPermission == .granted,
              let first = current.currentRoute.inputs.first, !first.uid.isEmpty, current.sampleRate > 0
        else { throw AIFailure(.permission) }
        inputID = first.uid
        sampleRate = current.sampleRate
    }

    func valid() -> Bool {
        let current = AVAudioSession.sharedInstance()
        return AVAudioApplication.shared.recordPermission == .granted &&
            current.currentRoute.inputs.first?.uid == inputID && current.sampleRate == sampleRate
    }
}

actor DeviceLiveSocket: LiveSocket {
    private var session: URLSession?
    private var channel: URLSessionWebSocketTask?
    private var closed = false

    func open(_ ticket: AISecret) async throws {
        try Task.checkCancellation()
        guard !closed, channel == nil else { throw AIFailure(.permission) }
        let request = try LiveWire.connect(ticket)
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.waitsForConnectivity = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForResource = 115
        let client = URLSession(configuration: config, delegate: NoLiveRedirect(), delegateQueue: nil)
        let task = client.webSocketTask(with: request)
        task.maximumMessageSize = LiveWire.maxReply
        session = client
        channel = task
        try Task.checkCancellation()
        task.resume()
    }

    func send(_ bytes: Data) async throws {
        try Task.checkCancellation()
        guard !closed, let channel, channel.currentRequest?.url?.absoluteString == LiveWire.socketRoute,
              bytes.count <= LiveInput.budget(LiveInput.maximumFrameBytes)
        else { throw AIFailure(.settings) }
        try await channel.send(.string(String(decoding: bytes, as: UTF8.self)))
    }

    func receive() async throws -> Data? {
        try Task.checkCancellation()
        guard !closed, let channel else { throw AIFailure(.cancelled) }
        let message: URLSessionWebSocketTask.Message
        do { message = try await channel.receive() }
        catch {
            if channel.closeCode == .normalClosure && !closed { return nil }
            throw AIFailure(.network)
        }
        guard !closed, channel.currentRequest?.url?.absoluteString == LiveWire.socketRoute else {
            throw AIFailure(.redirect)
        }
        switch message {
        case .data(let bytes): return bytes
        case .string(let text): return Data(text.utf8)
        @unknown default: throw AIFailure(.schema)
        }
    }

    func close() {
        closed = true
        channel?.cancel(with: .goingAway, reason: nil)
        session?.invalidateAndCancel()
        channel = nil
        session = nil
    }
}
#endif
