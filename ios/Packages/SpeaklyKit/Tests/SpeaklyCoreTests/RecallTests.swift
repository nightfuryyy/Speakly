import SpeaklyCore
import Testing

@Test func recallMatchesWebInBothDirectionsWithoutAssumingTranslationEquivalence() {
    let card = ReviewCard(id: "c", front: "She's ready.", back: "Cô ấy sẵn sàng.")
    #expect(card.matches(" \n CÔ   A\u{0302}\u{0301}Y SẴN SÀNG!", reversed: false))
    #expect(!card.matches("Co ay san sang", reversed: false))
    #expect(card.matches("She’s ready!", reversed: true))
    #expect(!card.matches(card.front, reversed: false))
    #expect(!card.matches(card.back, reversed: true))
    #expect(!card.matches("...", reversed: true))
}
