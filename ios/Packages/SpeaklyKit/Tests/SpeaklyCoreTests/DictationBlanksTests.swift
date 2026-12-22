import Foundation
@testable import SpeaklyCore
import Testing

@Test func dictationBlanksOfferEveryAnswerOnceAndGradeEqualWordsAlike() throws {
    let exercise = try #require(DictationBlanks(["That film, that song"], focusing: [0, 2, 3]))
    #expect(exercise.answers == ["That", "that", "song"])
    #expect(exercise.lines == [[.blank(0), .word("film,"), .blank(1), .blank(2)]])
    #expect(Set(exercise.choices) == [0, 1, 2])
    #expect(exercise.mistakes([:]) == [0, 1, 2])
    // The two "that" chips are interchangeable; the learner cannot tell them apart.
    #expect(exercise.mistakes([0: 1, 1: 0, 2: 2]).isEmpty)
    #expect(exercise.mistakes([0: 2, 1: 0, 2: 1]) == [0, 2])
}

@Test func dictationBlanksKeepPunctuationWithoutScoringIt() throws {
    let exercise = try #require(DictationBlanks(["\"Well, sit down?\" - No."], focusing: [2]))
    #expect(exercise.lines == [[.word("\"Well,"), .word("sit"), .blank(0, after: "?\""), .word("No.")]])
    #expect(exercise.answers == ["down"])
}

@Test func dictationBlanksStayShortAndIgnorePositionsOutsideTheLine() throws {
    let long = Array(repeating: "wonderful evening together", count: 16)
    let many = try #require(DictationBlanks(long))
    #expect(many.answers.count == DictationBlanks.limit)
    let focused = try #require(DictationBlanks(["Oh no"], focusing: [99]))
    #expect(focused.answers.count == 1)
    #expect(DictationBlanks([]) == nil)
    #expect(DictationBlanks(["…"]) == nil)
}

@Test func dictationMarksOnlyTheMissedCopyOfARepeatedWord() throws {
    let result = try MediaDictation.check(["What do you do"], answer: "what you do")
    let missing = try #require(result.corrections.first)
    #expect(result.corrections.count == 1)
    #expect(missing.kind == .missing && missing.expected == "do" && missing.referenceIndex == 1)
    let extra = try MediaDictation.check(["Hello"], answer: "hello there")
    #expect(extra.corrections.first?.referenceIndex == nil)
}

@Test func microphoneMeterSeparatesSilenceFromSpeech() {
    func level(_ decibels: Double) -> Double { MicLevel.display(Float(pow(10, decibels / 20))) }
    #expect(MicLevel.display(0) == 0 && MicLevel.display(.nan) == 0)
    #expect(level(-60) == 0)
    #expect(level(-10) == 1)
    let quiet = level(-40), normal = level(-25)
    #expect(quiet < 0.35 && normal > 0.65)
}
