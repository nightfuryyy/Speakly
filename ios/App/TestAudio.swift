#if DEBUG && targetEnvironment(simulator) && !INSTALL_A
import Foundation
import SpeaklyCore

@MainActor
final class TestAudio: PracticeAudio {
    var onInterruption: (@MainActor () -> Void)?
    private(set) var hasTake = false

    func playSample(_ path: String) async throws { try await Task.sleep(for: .milliseconds(120)) }
    func replay() async throws { try await Task.sleep(for: .milliseconds(120)) }
    func begin() async throws {
        if ProcessInfo.processInfo.arguments.contains("-denyMic") {
            throw PracticeError.microphoneDenied
        }
    }
    func finish() async throws { hasTake = true }
    func cancel() {}
    func clear() { hasTake = false }
}
#endif
