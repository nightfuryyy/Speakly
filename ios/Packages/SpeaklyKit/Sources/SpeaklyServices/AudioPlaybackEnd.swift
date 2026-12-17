import Foundation
import SpeaklyCore

/// Single-use completion for one audio start. Playback is successful only if
/// its own delegate reports successful completion, never just because it stopped.
@MainActor
final class AudioPlaybackEnd {
    enum Outcome: Equatable, Sendable {
        case played, failed, cancelled
    }

    private var outcome: Outcome?
    private var pending: CheckedContinuation<Void, any Error>?
    private var watchdog: Task<Void, Never>?
    private var started = false

    static func budget(duration: Double, rate: Double) throws -> Duration {
        guard duration.isFinite, duration > 0, duration <= 14_400,
              rate.isFinite, (0.5...1.25).contains(rate) else { throw PracticeError.unavailable }
        return .seconds(duration / rate + 4)
    }

    func wait(
        timeout: Duration,
        start: () -> Bool,
        position: (@MainActor () -> Double)? = nil
    ) async throws {
        try Task.checkCancellation()
        guard !started, timeout > .zero else { throw PracticeError.unavailable }
        started = true
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                if let outcome {
                    resume(continuation, with: outcome)
                    return
                }
                pending = continuation
                guard !Task.isCancelled else { resolve(.cancelled); return }
                guard start() else { resolve(.failed); return }
                guard pending != nil else { return }
                watchdog = Task { @MainActor [weak self] in
                    do {
                        guard let position else {
                            try await Task.sleep(for: timeout)
                            self?.resolve(.failed)
                            return
                        }
                        let clock = ContinuousClock()
                        let deadline = clock.now.advanced(by: timeout)
                        var lastProgress = clock.now
                        var lastPosition: Double = 0
                        while !Task.isCancelled {
                            try await Task.sleep(for: .milliseconds(200))
                            let now = clock.now
                            let value = position()
                            if value.isFinite && value > lastPosition + 0.005 {
                                lastPosition = value
                                lastProgress = now
                            }
                            if now >= deadline || lastProgress.duration(to: now) >= .seconds(4) {
                                self?.resolve(.failed)
                                return
                            }
                        }
                    } catch { return }
                }
            }
        } onCancel: {
            Task { @MainActor [weak self] in self?.resolve(.cancelled) }
        }
        try Task.checkCancellation()
    }

    func resolve(_ result: Outcome) {
        // A cancel/timeout/decoder error must never be changed into a success
        // by a late or duplicate delegate event.
        guard outcome == nil else { return }
        outcome = result
        watchdog?.cancel()
        watchdog = nil
        if let pending {
            self.pending = nil
            resume(pending, with: result)
        }
    }

    private func resume(_ continuation: CheckedContinuation<Void, any Error>, with result: Outcome) {
        switch result {
        case .played: continuation.resume()
        case .failed: continuation.resume(throwing: PracticeError.unavailable)
        case .cancelled: continuation.resume(throwing: CancellationError())
        }
    }
}

#if os(iOS)
import AVFoundation

/// One delegate per player prevents a stale event from a previous attempt
/// from advancing a newly opened lesson. Apple owns decoding and playback.
@MainActor
final class DevicePlaybackEnd: NSObject, AVAudioPlayerDelegate {
    private let gate = AudioPlaybackEnd()

    func play(_ audio: AVAudioPlayer) async throws {
        let timeout = try AudioPlaybackEnd.budget(
            duration: audio.duration, rate: audio.enableRate ? Double(audio.rate) : 1
        )
        audio.delegate = self
        defer { audio.delegate = nil }
        try await gate.wait(timeout: timeout, start: { audio.prepareToPlay() && audio.play() },
                            position: { audio.currentTime })
    }

    func cancel() { gate.resolve(.cancelled) }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in self?.gate.resolve(flag ? .played : .failed) }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: (any Error)?) {
        Task { @MainActor [weak self] in self?.gate.resolve(.failed) }
    }
}
#endif
