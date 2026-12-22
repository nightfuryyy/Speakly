import Foundation
@testable import SpeaklyCore
import Testing

private let start = Date(timeIntervalSince1970: 1_800_000_000)
private func queue(_ cards: [ReviewCard], due: [String: TimeInterval]) throws -> ReviewQueue {
    ReviewQueue(cards: cards, schedule: try due.mapValues {
        try ReviewInterval(days: 0, dueAt: start.addingTimeInterval($0).timeIntervalSince1970 * 1_000)
    })
}

@Test func reviewSessionKeepsTheCardBeingAnsweredWhenAnotherFallsDue() throws {
    let new = ReviewCard(id: "new", front: "Hello", back: "Xin chào")
    let again = ReviewCard(id: "again", front: "Thanks", back: "Cảm ơn")
    let cards = [new, again]
    let queue = try queue(cards, due: ["again": 600])
    var session = ReviewSession()
    session.pin(session.currentCard(in: queue, available: cards, now: start).card?.id)
    #expect(session.activeCardID == "new")

    let later = start.addingTimeInterval(660)
    #expect(queue.summary(now: later).first?.id == "again")
    #expect(session.currentCard(in: queue, available: cards, now: later).card?.id == "new")

    session.recordGrade(.good)
    #expect(session.currentCard(in: queue, available: cards, now: later).card?.id == "again")
}

@Test func reviewSessionDropsADeletedCardAndCountsRecall() throws {
    let first = ReviewCard(id: "a", front: "One", back: "Một")
    let second = ReviewCard(id: "b", front: "Two", back: "Hai")
    var session = ReviewSession()
    session.pin("a")
    let left = try queue([second], due: [:])
    #expect(session.currentCard(in: left, available: [second], now: start).card?.id == "b")

    let both = try queue([first, second], due: [:])
    session.skip("a")
    #expect(session.currentCard(in: both, available: [first, second], now: start).card?.id == "b")
    session.recordGrade(.again)
    session.recordGrade(.easy)
    #expect(session.gradedCount == 2 && session.recalledCount == 1)
    session.reset()
    #expect(session == ReviewSession())
}

@Test func reviewSessionLetsGoOfACardThatNoLongerNeedsAnAnswer() throws {
    // A restored backup can schedule the card on screen for next week.
    let first = ReviewCard(id: "a", front: "One", back: "Một")
    let second = ReviewCard(id: "b", front: "Two", back: "Hai")
    var session = ReviewSession()
    session.pin("a")
    let restored = try queue([first, second], due: ["a": 604_800.0])
    #expect(!restored.isWaiting("a", now: start) && restored.isWaiting("b", now: start))
    #expect(session.currentCard(in: restored, available: [first, second], now: start).card?.id == "b")
}
