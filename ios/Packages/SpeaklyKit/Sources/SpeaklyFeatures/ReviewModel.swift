import Foundation
import Observation
import SpeaklyCore

@MainActor @Observable
public final class ReviewModel {
    private let storage: any ReviewWorkspace
    // Playback and bookmarks share one storage revision. Serialize these
    // in interaction order; never replay destructive edits or an import.
    @ObservationIgnored private var pending: [ReviewChange] = []
    @ObservationIgnored private var refreshRequested = false
    public private(set) var page: ReviewPage?
    public private(set) var saving = false
    public private(set) var issue: ReviewDataError?
    var requestedSentenceList: Bool?
    public func openScheduled(sentences: Bool) { requestedSentenceList = sentences }

    public init(storage: any ReviewWorkspace) {
        self.storage = storage
    }

    public var starterIDs: Set<String> { page?.starterIDs ?? [] }
    public var savedIDs: Set<String> { Set(page?.stars ?? []) }
    public var canEdit: Bool { page?.recovered == false && !saving }

    public func refresh() {
        guard !saving else { refreshRequested = true; return }
        saving = true
        Task {
            defer { complete() }
            do {
                page = try await storage.open()
                issue = nil
            } catch {
                issue = .unreadableSnapshot
            }
        }
    }

    public func change(_ change: ReviewChange, onSuccess: (@MainActor () -> Void)? = nil) {
        if page?.recovered == true {
            pending.removeAll()
            issue = .recoveryRequired
            return
        }
        if onSuccess == nil, saving || page == nil {
            switch change {
            case .practice, .toggle, .pace: break
            default: return
            }
            guard pending.count < 64 else { issue = .unreadableSnapshot; return }
            pending.append(change)
            if !saving { refresh() }
            return
        }
        guard let page, !saving else { return }
        saving = true
        issue = nil
        Task {
            defer { complete() }
            do {
                self.page = try await save(change, startingAt: page)
                onSuccess?()
            } catch {
                issue = (error as? ReviewDataError) ?? .unreadableSnapshot
                if issue == .staleRevision || issue == .recoveryRequired {
                    pending.removeAll()
                    self.page = try? await storage.open()
                }
            }
        }
    }

    // Recording, dictation and profile edits may finish independently. Once,
    // after a failed compare-and-swap, pick up the newer snapshot only when
    // the groups used by this whole pending queue are unchanged. Never replay
    // a grade, card mutation, conflict with an import, or a successful write.
    private func save(_ change: ReviewChange, startingAt prior: ReviewPage) async throws -> ReviewPage {
        do {
            return try await storage.save(change, revision: prior.revision)
        } catch ReviewDataError.staleRevision {
            switch change {
            case .practice, .toggle, .pace: break
            default: throw ReviewDataError.staleRevision
            }
            let fresh = try await storage.open()
            guard fresh.revision != prior.revision, !fresh.recovered,
                  fresh.stars == prior.stars, fresh.pace == prior.pace,
                  fresh.stats.days == prior.stats.days, fresh.stats.done == prior.stats.done
            else { throw ReviewDataError.staleRevision }
            return try await storage.save(change, revision: fresh.revision)
        }
    }

    private func complete() {
        saving = false
        if refreshRequested {
            refreshRequested = false
            refresh()
        } else if page != nil, issue == nil, !pending.isEmpty {
            change(pending.removeFirst())
        }
    }

    public func clearIssue() { issue = nil }
}
