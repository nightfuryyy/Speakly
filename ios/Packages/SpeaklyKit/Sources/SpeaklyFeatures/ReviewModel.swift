import Foundation
import Observation
import SpeaklyCore

@MainActor @Observable
public final class ReviewModel {
    private let storage: any ReviewWorkspace
    public private(set) var page: ReviewPage?
    public private(set) var saving = false
    public private(set) var issue: ReviewDataError?

    public init(storage: any ReviewWorkspace) {
        self.storage = storage
    }

    public var starterIDs: Set<String> { page?.starterIDs ?? [] }
    public var savedIDs: Set<String> { Set(page?.stars ?? []) }

    public func refresh() {
        guard !saving else { return }
        saving = true
        Task {
            defer { saving = false }
            do {
                page = try await storage.open()
                issue = nil
            } catch {
                issue = .unreadableSnapshot
            }
        }
    }

    public func change(_ change: ReviewChange, onSuccess: (@MainActor () -> Void)? = nil) {
        guard let page, !saving else { return }
        saving = true
        issue = nil
        Task {
            defer { saving = false }
            do {
                self.page = try await storage.save(change, revision: page.revision)
                onSuccess?()
            } catch {
                issue = (error as? ReviewDataError) ?? .unreadableSnapshot
                if issue == .staleRevision { self.page = try? await storage.open() }
            }
        }
    }

    public func clearIssue() { issue = nil }
}
