import Foundation
import SpeaklyCore
@testable import SpeaklyServices
import Testing

@MainActor @Test func playbackRequiresPositiveCompletionAndTerminalEventsAreOneShot() async throws {
    let failed = AudioPlaybackEnd()
    await #expect(throws: PracticeError.unavailable) {
        try await failed.wait(timeout: .seconds(1), start: {
            failed.resolve(.failed)
            failed.resolve(.played)
            return true
        })
    }
    let completed = AudioPlaybackEnd()
    try await completed.wait(timeout: .seconds(1), start: {
        completed.resolve(.played)
        completed.resolve(.failed)
        return true
    })
}

@MainActor @Test func playbackStartFailureAndMissingCallbacksNeverComplete() async {
    let refused = AudioPlaybackEnd()
    await #expect(throws: PracticeError.unavailable) {
        try await refused.wait(timeout: .seconds(1), start: { false })
    }
    let silent = AudioPlaybackEnd()
    await #expect(throws: PracticeError.unavailable) {
        try await silent.wait(timeout: .milliseconds(25), start: { true })
    }
}

@MainActor @Test func playbackCancellationBeforeOrDuringPlaybackCannotBecomeSuccess() async {
    let before = AudioPlaybackEnd()
    before.resolve(.cancelled)
    await #expect(throws: CancellationError.self) {
        try await before.wait(timeout: .seconds(1), start: {
            Issue.record("Stale playback started")
            return true
        })
    }

    let during = AudioPlaybackEnd()
    let task = Task { @MainActor in
        try await during.wait(timeout: .seconds(1), start: {
            withUnsafeCurrentTask { $0?.cancel() }
            during.resolve(.played)
            return true
        })
    }
    await #expect(throws: CancellationError.self) { try await task.value }
}

@MainActor @Test func playbackWatchdogUsesEffectiveRateAndRejectsInvalidDuration() throws {
    #expect(try AudioPlaybackEnd.budget(duration: 45, rate: 0.5) == .seconds(94))
    #expect(try AudioPlaybackEnd.budget(duration: 90, rate: 1.25) == .seconds(76))
    for value in [0, .infinity, .nan, 15_000] {
        #expect(throws: PracticeError.unavailable) { try AudioPlaybackEnd.budget(duration: value, rate: 1) }
    }
}
