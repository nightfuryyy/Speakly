import Foundation

/// One sitting of review. The card on screen stays put while the queue changes around it:
/// a card that falls due mid-answer must not replace the one being typed.
public struct ReviewSession: Equatable, Sendable {
    public private(set) var activeCardID: String?
    public private(set) var skipped: Set<String> = []
    public private(set) var gradedCount = 0
    public private(set) var recalledCount = 0

    public init() {}

    /// The pinned card while it still exists and still needs an answer, otherwise the first in the queue.
    public func currentCard(in queue: ReviewQueue, available: [ReviewCard],
                            now: Date) -> (card: ReviewCard?, summary: ReviewQueue.Summary) {
        let summary = queue.summary(now: now, skipping: skipped)
        let pinned = activeCardID.flatMap { id in
            queue.isWaiting(id, now: now) ? available.first { $0.id == id } : nil
        }
        return (pinned ?? summary.first, summary)
    }

    /// Call with the card now on screen.
    public mutating func pin(_ id: String?) { activeCardID = id }

    public mutating func recordGrade(_ grade: ReviewGrade) {
        activeCardID = nil
        gradedCount += 1
        if grade != .again { recalledCount += 1 }
    }

    public mutating func skip(_ id: String) {
        skipped.insert(id)
        activeCardID = nil
    }

    public mutating func clearSkipped() {
        skipped.removeAll()
        activeCardID = nil
    }

    /// Another deck or kind of card starts a new sitting.
    public mutating func reset() { self = Self() }
}
