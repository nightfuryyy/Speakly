import Foundation
import Observation
import SpeaklyCore

@MainActor @Observable
final class RecordingRequestState {
    var config: AIState?
    var result: CloudFeedback?
    var failure: AIFailure?
    var stage: CloudStage = .preparing
    var busy = false
    private var token = UUID()
    private var operation: Task<Void, Never>?

    func stop(clearResult: Bool = false) {
        token = UUID()
        operation?.cancel()
        operation = nil
        busy = false
        if clearResult { result = nil }
        failure = nil
        stage = .preparing
    }

    func refresh(_ snapshot: AIState) {
        if config?.revision != snapshot.revision { stop(clearResult: true) }
        config = snapshot
    }

    func waitForUpdates() async { await operation?.value }

    func start(client: any CloudReviewClient, target: String,
               english: Bool, grant: CloudApproval, model: PracticeModel, takeID: UUID) {
        guard !busy, model.mode == .idle, model.onlineReviewEligible, model.shareableTakeID == takeID,
              let source = model.recordingSource as? any ReviewTakeSource else { return }
        stop(clearResult: true)
        let id = token
        busy = true
        let update: @Sendable (CloudStage) -> Void = { [weak self] progress in
            Task { @MainActor [weak self] in
                guard let self, self.token == id, self.busy else { return }
                self.stage = progress
            }
        }
        operation = Task { @MainActor in
            defer { if id == token { busy = false; operation = nil } }
            do {
                let current = await client.snapshot()
                guard token == id, !Task.isCancelled else { return }
                config = current
                guard grant.valid(in: current), model.mode == .idle,
                      model.onlineReviewEligible, model.shareableTakeID == takeID else { throw AIFailure(.cancelled) }
                let data = try source.takeForApprovedReview()
                let response = try await client.reviewRecording(audio: data, target: target, english: english,
                                                                 approval: grant, update: update)
                let latest = await client.snapshot()
                guard id == token, !Task.isCancelled, grant.valid(in: latest),
                      model.onlineReviewEligible, model.shareableTakeID == takeID else { return }
                result = response
            } catch {
                let snapshot = await client.snapshot()
                guard id == token, !Task.isCancelled else { return }
                config = snapshot
                failure = (error as? AIFailure) ?? AIFailure(.cancelled)
            }
        }
    }
}
