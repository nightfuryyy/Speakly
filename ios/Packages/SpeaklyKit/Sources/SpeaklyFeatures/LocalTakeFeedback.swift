import Foundation
import Observation
import SpeaklyCore

/// Lives exactly as long as the current prompt/take on the in-memory player.
@MainActor @Observable
final class LocalTakeFeedback {
    enum Notice: Equatable {
        case permission, unavailable, noWords, timeout, tooLong, textLimit, comparisonLimit
    }

    var expanded = false
    private(set) var draft = ""
    private(set) var edited = false
    private(set) var comparison: MediaDictation?
    private(set) var notice: Notice?
    private(set) var reading = false
    private(set) var canOfferAutomatic = false
    private(set) var automatic = false
    private(set) var automaticRead = false
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var ticket = UUID()
    @ObservationIgnored private var lastAttempt: UUID?

    func setAutomatic(_ enabled: Bool) {
        guard !enabled || canOfferAutomatic else { return }
        automatic = enabled
        if !enabled && automaticRead { cancel() }
    }

    func edit(_ text: String) {
        guard !reading else { return }
        guard text.utf8.count <= MediaDictation.maximumAnswerBytes,
              text.utf16.count <= LocalComparison.maximumDraftUnits else {
            comparison = nil
            notice = .textLimit
            return // Reject an oversized paste, never grade a silently truncated prefix.
        }
        // Resigning focus can re-submit the exact value after Compare ran.
        guard notice == .textLimit || !draft.utf8.elementsEqual(text.utf8) else { return }
        comparison = nil
        edited = !text.isEmpty
        draft = text
        notice = nil
    }

    func check(_ prompt: LocalFeedbackPrompt) {
        guard notice != .textLimit else { return }
        comparison = nil
        notice = nil
        guard let reference = prompt.reference else { return }
        guard MediaDictation.containsWords(draft) else { notice = .noWords; return }
        do { comparison = try LocalComparison.result(reference: reference, draft: draft) }
        catch { notice = .comparisonLimit }
    }

    func transcribe(_ model: PracticeModel, prompt: LocalFeedbackPrompt, automatically: Bool = false,
                    readAlongPreference: Bool = false) {
        guard model.mode == .idle, let take = model.shareableTakeID, !reading else { return }
        let optedIn = automatic || (readAlongPreference && prompt.reference != nil)
        guard !automatically || (optedIn && lastAttempt != take && draft.isEmpty) else { return }
        expanded = true
        guard draft.isEmpty else { return } // Reopen the edited draft; never overwrite it.
        let generation = UUID()
        ticket = generation
        lastAttempt = take
        notice = nil
        automaticRead = automatically
        reading = true
        task = Task { @MainActor [weak self] in
            // Never open TCC for an automatic retry, even if permission was revoked.
            let result: Result<String, any Error>
            do { result = .success(try await model.localTranscript(requestPermission: !automatically)) }
            catch { result = .failure(error) }
            guard let self, ticket == generation, !Task.isCancelled else { return }
            reading = false
            automaticRead = false
            task = nil
            guard take == model.shareableTakeID, model.mode == .idle else { return }
            switch result {
            case let .success(value):
                let words = value.trimmingCharacters(in: .whitespacesAndNewlines)
                guard words.utf16.count <= LocalComparison.maximumDraftUnits else { notice = .textLimit; return }
                guard MediaDictation.containsWords(words) else { notice = .noWords; return }
                edited = false
                draft = words
                if !automatically { canOfferAutomatic = true }
                check(prompt)
            case let .failure(error):
                if error is CancellationError { return }
                switch error as? LocalTranscriptError {
                case .permission:
                    notice = .permission
                    automatic = false
                    canOfferAutomatic = false
                case .noResult: notice = .noWords
                case .tooLong: notice = .tooLong
                case .timeout: notice = .timeout
                default: notice = .unavailable
                }
            }
        }
    }

    func cancel() {
        ticket = UUID()
        task?.cancel()
        task = nil
        reading = false
        automaticRead = false
    }

    func newTake() {
        cancel()
        draft = ""
        edited = false
        comparison = nil
        notice = nil
        expanded = false
        lastAttempt = nil
    }

    func leave() {
        // Replay can still own this same take after a tab switch. Rehydrate
        // its editor, not a pending task or automatic permission, on return.
        cancel()
        automatic = false
        canOfferAutomatic = false
    }

    func resetPrompt() {
        newTake()
        leave()
    }
}
