import Foundation
import SpeaklyCore
import SpeaklyServices
import Testing

@Test func interviewProfilePinsQuestionOrderAcrossAllSettings() throws {
    let tracks = InterviewTrack.bundled
    #expect(tracks.map(\.id) == ["general", "software", "product", "sales"])
    #expect(tracks.allSatisfy { $0.isValid && $0.questions.count == 6 })
    #expect(InterviewLevel.allCases.count == 3)
    for track in tracks {
        for level in InterviewLevel.allCases {
            for size in [3, 6] {
                var profile = InterviewProfile()
                profile.trackId = track.id
                profile.level = level
                profile.size = size
                var run = try InterviewRun(profile: profile, tracks: Array(tracks.reversed()))
                #expect(run.questions == Array(track.questions.prefix(size)))
                for expected in run.questions {
                    #expect(run.question == expected)
                    #expect(expected.tipEN?.isEmpty == false)
                    #expect(expected.card(id: run.questionID).webSentenceID == nil)
                    try run.advance(answer: "", recorded: false)
                }
                #expect(run.question == nil)
                #expect(run.answered == 0)
                #expect(run.entries.count == size)
                #expect(throws: InterviewError.complete) { try run.advance(answer: "", recorded: false) }
            }
        }
    }
}

@Test func unavailableInterviewTrackPreservesTheSavedSelection() throws {
    var profile = InterviewProfile()
    profile.trackId = "qa-private-preference"
    profile.size = 9
    profile.currentJob = String(repeating: "x", count: 241)
    let run = try InterviewRun(profile: profile, tracks: [])
    #expect(run.track.id == "general")
    #expect(run.profile.trackId == "qa-private-preference")
    #expect(run.profile.currentJob.count == 240)
    #expect(run.questions.count == 3)
    #expect(!InterviewTrack.validSlug("bad/slug"))
    #expect(!InterviewTrack.validSlug("bad\n"))
    #expect(!InterviewTrack.validSlug(String(repeating: "x", count: 121)))
}

@Test func generatedInterviewQuestionsRequireCountVisibilityAndUniqueness() throws {
    func payload(_ names: [String]) throws -> Data {
        let rows = names.map { ["en": $0, "vi": "Bản dịch", "tip": "Gợi ý"] }
        return try JSONSerialization.data(withJSONObject: ["questions": rows])
    }
    let valid = try payload([" Q1 ", "Q2", String(repeating: "a", count: 351)])
    let questions = try InterviewPrompt.generated(valid, count: 3)
    #expect(questions[0].en == "Q1" && questions[2].en.utf16.count == 350)
    #expect(questions[0].example == nil)
    for bad in [["Q1", " Q1 ", "Q3"], ["Q1", "q1", "Q3"], ["Q1", "\u{200B}", "Q3"], ["Q1"]] {
        let input = try payload(bad)
        #expect(throws: InterviewError.invalidQuestions) { _ = try InterviewPrompt.generated(input, count: 3) }
    }
    #expect(throws: InterviewError.invalidQuestions) { _ = try InterviewPrompt.generated(valid, count: 6) }
}

@Test func interviewReviewOnlyConsumesConfirmedTextAndOptionalOneLevelFollowUp() throws {
    var profile = InterviewProfile()
    profile.remember = true
    profile.preferences = "Private profile; do not include in notes"
    var run = try InterviewRun(profile: profile)
    #expect(throws: InterviewError.noAnswer) { _ = try run.request(" ") }
    let request = try run.request(" I wrote tests. ")
    #expect(!request.profile.remember)
    #expect(request.previousAnswer == nil)
    #expect(request.answer == "I wrote tests.")
    let response = Data(#"{"usage":"","content":"Say what changed.","reply":"What happened?","translation":"Điều gì xảy ra?","hint":"Nêu kết quả."}"#.utf8)
    let feedback = try InterviewReview.decode(response)
    try run.advance(answer: request.answer, recorded: false, review: feedback, askFollowUp: true)
    #expect(run.index == 0 && run.question?.en == "What happened?")
    let follow = try run.request("Fewer errors.")
    #expect(follow.previousAnswer == request.answer)
    #expect(throws: InterviewError.noFollowUp) {
        try run.advance(answer: follow.answer, recorded: false, review: feedback, askFollowUp: true)
    }
    try run.advance(answer: "", recorded: true)
    #expect(run.index == 1 && run.extraCount == 1 && run.answered == 2 && run.reviewed == 1)
    let notes = run.report(english: true)
    #expect(!notes.contains(profile.preferences))
    #expect(notes.contains("Recording made; transcript not kept in notes."))
    #expect(run.report(english: false).contains("Đã ghi âm; ghi chú không lưu bản chép lời."))
    let unsupported = Data(#"{"pronunciation":"No audio"}"#.utf8)
    #expect(throws: InterviewError.invalidReview) { _ = try InterviewReview.decode(unsupported) }
}

@Test func interviewPrivacyAndStaleProfileProtection() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = ReviewSnapshotStore(directory: directory)
    let profiles = InterviewProfiles(store: store)
    let empty = try await profiles.read()
    #expect(empty.profile == nil)
    var profile = InterviewProfile()
    profile.title = "Confirmed role"
    profile.level = .experienced
    await #expect(throws: ReviewDataError.invalidEntry) {
        _ = try await profiles.replace(profile, expected: nil)
    }
    var study = WebStudyBackup()
    try study.setGroup("speakly-stars", value: ["0-2"])
    let first = try await store.commit(study, replacing: nil)
    profile.remember = true
    let saved = try await profiles.replace(profile, expected: first.revision)
    #expect(saved.profile == profile)
    let loaded = try await profiles.read()
    #expect(loaded.profile == profile)
    let snapshot = try await store.read()
    let safe = try snapshot.study.export()
    #expect(!String(decoding: safe, as: UTF8.self).contains(profile.title))
    await #expect(throws: ReviewDataError.staleRevision) {
        _ = try await profiles.replace(nil, expected: first.revision)
    }
    _ = try await profiles.replace(nil, expected: saved.revision)
    let current = try await store.read()
    #expect(!current.study.includedGroups.contains(WebStudyBackup.interviewProfileGroup))
    let stars = try current.study.group("speakly-stars", as: [String].self)
    #expect(stars == ["0-2"])
}
