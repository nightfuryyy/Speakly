#if DEBUG && targetEnvironment(simulator) && !INSTALL_A
import Foundation
import SpeaklyCore

/// Only the simulator preflight may write a data-free marker. The CI process
/// chooses a fresh UUID and checks that this exact run loaded its first lesson.
enum SimulatorSmoke {
    static func ready() {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-uiTesting"), args.contains("-preflightSmoke"),
              let slot = args.firstIndex(of: "-fixtureRun"), slot + 1 < args.count,
              let run = UUID(uuidString: args[slot + 1]) else { return }
        let marker = FileManager.default.temporaryDirectory
            .appendingPathComponent("speakly-ready-\(run.uuidString)")
        try? Data("ready".utf8).write(to: marker, options: .atomic)
    }
}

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
