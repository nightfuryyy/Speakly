import Foundation
import Testing
import SpeaklyCore
@testable import SpeaklyFeatures

@Test func mediaWordComparisonUsesWebNormalization() throws {
    let exact = try MediaDictation.check(["I’m travelling by train."], answer: "im traveling by train!")
    #expect(exact.score == 100)
    #expect(exact.corrections.isEmpty)
    let missing = try MediaDictation.check(["Can we meet tomorrow?"], answer: "can meet tomorrow")
    #expect(missing.score == 75)
    #expect(missing.corrections.first?.expected == "we")
    #expect(missing.corrections.first?.kind == .missing)
    for answer in ["", " \t\n\u{00A0}", "...?!—‘’'-", "🙂👩🏻‍🎓"] {
        #expect(!MediaDictation.containsWords(answer))
        // The shared alignment still supports revealing an unanswered transcript.
        let comparison = try MediaDictation.check(["Hello."], answer: answer)
        #expect(comparison.score == 0)
        #expect(comparison.edits.map(\.kind) == [.missing])
    }
    let answer = "I’m re checking the cafe\u{0301} at １２!"
    #expect(MediaDictation.containsWords(answer))
    #expect(MediaDictation.containsWords("你好"))
    #expect(MediaDictation.containsWords("１２"))
    let boundary = String(repeating: "é", count: MediaDictation.maximumAnswerBytes / 2)
    #expect(MediaDictation.containsWords(boundary))
    #expect(!MediaDictation.containsWords(boundary + "a"))
    #expect(try MediaDictation.check(["word"], answer: boundary).score == 0)
    #expect(throws: PracticeError.content) { _ = try MediaDictation.check(["word"], answer: boundary + "a") }
    let comparison = try MediaDictation.check(["I'm re-checking the café at 12."], answer: answer)
    #expect(comparison.score == 100)
}

@Test func mediaWordComparisonPreservesExactWords() throws {
    let result = try MediaDictation.check(["We go now"], answer: "We we went now")
    #expect(result.score == 50)
    #expect(result.edits.map(\.kind) == [.extra, .correct, .wrong, .correct])
    #expect(result.edits[2].actual == "went")
    #expect(result.edits[2].expected == "go")
    let trailing = try MediaDictation.check(["I need a break."], answer: "I need a break now.")
    #expect(trailing.score == 80)
    #expect(trailing.corrections.first?.kind == .extra)
}

@Test func mediaOversizedInputFailsBeforeAlignment() {
    #expect(throws: PracticeError.content) {
        try MediaDictation.check(["Hi"], answer: String(repeating: "A", count: 4097))
    }
    #expect(throws: PracticeError.content) {
        try MediaDictation.check(["Hi"], answer: String(repeating: "a ", count: 513))
    }
}

@Test func mediaMelodyMatchesWebBeatAndRests() throws {
    let song = MediaMelody(bpm: 104, rows: [[64, 0], [69]])
    #expect(song.samplesPerBeat == 9231)
    #expect(song.lineStarts == [0, 18_462.0 / 16_000.0])
    let data = try song.wave()
    let second = try song.wave(line: 1)
    let expectedLength: Int = 44 + 9231 * 6
    #expect(data.count == expectedLength)
    #expect(Array(data.prefix(4)) == Array("RIFF".utf8))
    #expect(Array(data[20..<24]) == [1, 0, 1, 0])
    #expect(Array(data[24..<28]) == [128, 62, 0, 0])
    let noteEnd: Int = 44 + 18462
    let restEnd: Int = 44 + 36924
    let noteAudible = data[44..<noteEnd].contains { $0 != 0 }
    let restSilent = data[noteEnd..<restEnd].allSatisfy { $0 == 0 }
    #expect(noteAudible)
    #expect(restSilent)
    #expect(Data(data.suffix(18462)) == Data(second.dropFirst(44)))
}

@Test func mediaMelodyRejectsInvalidScores() {
    #expect(throws: PracticeError.content) { try MediaMelody(bpm: 0, rows: [[42]]).wave() }
    #expect(throws: PracticeError.content) { try MediaMelody(bpm: 90, rows: [[101]]).wave() }
    #expect(throws: PracticeError.content) { try MediaMelody(bpm: 90, rows: [[60]]).wave(line: -1) }
}

@Test func mediaLinksAllowOnlyReviewedDestinations() throws {
    let good = try #require(URL(string: "https://learnenglish.britishcouncil.org/free-resources/"))
    #expect(MediaLibrary.permitsExternalLink(good))
    for raw in ["https://www.newyorker.com.invalid/watch", "http://archive.org/details",
                "https://archive.org:8888/details", "https://archive.org/details?query=1",
                "file:///tmp/book", "https://someone@archive.org/details"] {
        let url = try #require(URL(string: raw))
        #expect(!MediaLibrary.permitsExternalLink(url))
    }
}


@Test func bundledDictationTurnSealsGradedAnswerAgainstDuplicateAndLateKeyboardWrites() throws {
    let reference = ["What can I do for you?", "Well, would you mind if I sat down?"]
    var draft = DictationTurn()
    let firstEditor = draft.entryID
    draft.receive("?!", from: firstEditor)
    #expect(!draft.canCheck)
    let punctuation = draft.grade(reference)
    #expect(punctuation == nil)

    // An oversized paste must not silently fall back to the prior, shorter answer.
    let submitted = "?! What can I do for you? Synthetic word"
    draft.receive(submitted, from: firstEditor)
    draft.receive(String(repeating: "x", count: MediaDictation.maximumAnswerBytes + 1), from: firstEditor)
    draft.receive(submitted, from: firstEditor)
    #expect(!draft.canCheck && draft.answer == submitted)
    draft.receive(submitted + "!", from: firstEditor)
    let firstResult = draft.grade(reference)
    let graded = try #require(firstResult)
    #expect(graded.score == 43)
    draft.receive(submitted + "!", from: firstEditor) // same-value resign-focus write
    draft.receive(submitted, from: firstEditor)      // delayed normalization write
    #expect(draft.result == graded && draft.answer == submitted + "!")
    let duplicate = draft.grade(reference)
    #expect(duplicate == nil) // A second tap is not a second persisted submission.

    draft.edit()
    draft.receive("late text", from: firstEditor)
    #expect(draft.entryID != firstEditor && draft.answer == submitted + "!" && draft.result == nil)
    let secondEditor = draft.entryID
    draft.receive("can I do for you well would you mind if I sat down synthetic", from: secondEditor)
    let secondResult = draft.grade(reference)
    let missing = try #require(secondResult)
    #expect(missing.score == 86)
    #expect(missing.corrections.compactMap(\.expected) == ["What"])
    #expect(missing.corrections.contains { $0.kind == .extra && $0.actual == "synthetic" })

    draft = DictationTurn()
    draft.receive("detached field callback", from: secondEditor)
    #expect(draft.answer.isEmpty && draft.result == nil && !draft.canCheck)
}
