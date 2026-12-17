import Foundation
import SpeaklyCore
import Testing

@Test func privatePracticeKeepsTitlesTogetherAndIncludesWholePassage() throws {
    #expect(LearningDraft.reading(" \n\t") == nil)
    let text = "Dr. Lee paid $2.50. Where is Mr. James? At home!"
    let deck = try #require(LearningDraft.reading(text))
    #expect(deck.isDraft)
    #expect(deck.cards.map(\.text) == [text, "Dr. Lee paid $2.50.", "Where is Mr. James?", "At home!"])
    #expect(deck.cards.allSatisfy { $0.webSentenceID == nil && $0.bundledClip == nil })
    let whole = try #require(LearningDraft.reading(text, wholeOnly: true))
    #expect(whole.cards.map(\.text) == [text])
    let single = try #require(LearningDraft.reading("Just one line."))
    #expect(single.cards.count == 1)
    let prefix = String(repeating: "a", count: 1_299)
    #expect(LearningDraft.limit(prefix + "👋!", to: 1_300) == prefix)
    #expect(LearningDraft.limit("A👋B", to: 3) == "A👋")
}

@Test func privateRoleplayHasScriptedFollowUpsAndNoPersistentCursor() throws {
    #expect(LearningDraft.roleplay(goal: " ", role: "B", opening: "C") == nil)
    #expect(LearningDraft.roleplay(goal: "A", role: " ", opening: "C") == nil)
    #expect(LearningDraft.roleplay(goal: "A", role: "B", opening: "\n") == nil)
    let deck = try #require(LearningDraft.roleplay(goal: "New deadline", role: "Client",
                                                    opening: "When can we start?"))
    #expect(deck.isDraft)
    #expect(deck.cards.count == 5)
    #expect(deck.cards[0].text == "When can we start?")
    #expect(deck.cards[1].text == "Could you tell me a little more about that?")
    #expect(deck.cards.allSatisfy { $0.answer == nil && $0.webSentenceID == nil && $0.bundledClip == nil })
    let scratch = LearningDraftStore()
    var state = scratch.progress()
    state.setTurns(5, in: deck)
    state.select(4, in: deck)
    scratch.save(state)
    #expect(scratch.progress().lastDeck == nil)
}
