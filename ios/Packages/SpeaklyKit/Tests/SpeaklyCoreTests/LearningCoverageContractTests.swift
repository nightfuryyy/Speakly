import Foundation
import SpeaklyCore
import Testing

private func coverageFixture(_ section: String) throws -> Data {
    let folder = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { file, _ in file.deletingLastPathComponent() }
    return try Data(contentsOf: folder.appendingPathComponent("Generated/" + section + "/library.json"))
}

@Test func fiveMinuteCursorsAndDeadlineRemainIndependentAfterRoundTrip() throws {
    let catalog = try LearningCatalog.decode(coverageFixture("Learning"))
    let routines = catalog.matching(.routine)
    let first = try #require(routines.first)
    let second = try #require(routines.dropFirst().first)
    let zone = try #require(TimeZone(identifier: "America/New_York"))
    let formatter = ISO8601DateFormatter()
    let beforeDST = try #require(formatter.date(from: "2026-03-07T23:10:00Z"))
    // An unscheduled first lesson is intentionally not a reminder deadline.
    var state = LearningProgress()
    state.select(2, in: first)
    state.usedHint(first)
    state.select(3, in: second)
    state.schedule(second, now: beforeDST, timeZone: zone)

    var restored = try JSONDecoder().decode(LearningProgress.self, from: JSONEncoder().encode(state))
    #expect(restored.index(first) == 2)
    #expect(restored.index(second) == 0)
    #expect(restored.completed == [second.id])
    #expect(restored.reviewDates[first.id] == nil)
    #expect(restored.reviewDates[second.id] == "2026-03-08")
    #expect(restored.nextRoutineDay(in: catalog) == "2026-03-08")
    #expect(!restored.due(second, today: "2026-03-07"))
    #expect(restored.due(second, today: "2026-03-08"))
    #expect(restored.recommendedDays(second) == 3)
    #expect(restored.recommendedDays(first) == 1)

    let afterDST = try #require(formatter.date(from: "2026-03-08T23:10:00Z"))
    restored.select(3, in: first)
    restored.schedule(first, now: afterDST, timeZone: zone)
    #expect(restored.reviewDates[first.id] == "2026-03-09")
    #expect(restored.nextRoutineDay(in: catalog) == "2026-03-08")
    #expect(restored.completed == [first.id, second.id])
}

@Test func sameDueInstantAdoptsTheChosenLocalHourAfterATimeZoneChange() throws {
    let formatter = ISO8601DateFormatter()
    let now = try #require(formatter.date(from: "2027-06-12T12:00:00Z"))
    let due = try #require(formatter.date(from: "2027-06-12T13:05:00Z"))
    let clock = try #require(ReviewTime(hour: 19, minute: 0))
    let hoChiMinh = try #require(TimeZone(identifier: "Asia/Ho_Chi_Minh"))
    let losAngeles = try #require(TimeZone(identifier: "America/Los_Angeles"))
    let inVietnam = try #require(clock.firstSlot(due: due, now: now, timeZone: hoChiMinh))
    let inCalifornia = try #require(clock.firstSlot(due: due, now: now, timeZone: losAngeles))

    #expect(inVietnam == formatter.date(from: "2027-06-13T12:00:00Z"))
    #expect(inCalifornia == formatter.date(from: "2027-06-13T02:00:00Z"))
    #expect(inCalifornia > due && inVietnam > due)
    // Pure calculation. Actual iOS delivery while the app was closed is separate.
    #expect(ReviewReminderRequest.identifier == "speakly.review.daily.v1")
}

@Test func everyBundledInstrumentalLineMatchesItsSampleRangeInTheFullMelody() throws {
    let media = try MediaLibrary.decode(coverageFixture("Media"))
    let withTune = media.songs.filter { $0.melody != nil }
    #expect(withTune.count == 4)
    #expect(media.songs.count - withTune.count == 2)
    for song in withTune {
        let tune = try #require(song.melody)
        let all = try tune.wave()
        #expect(tune.lineStarts.count == song.lines.count)
        var offset = 44
        for (i, notes) in tune.rows.enumerated() {
            let length = notes.count * tune.samplesPerBeat * 2
            let end = offset + length
            try #require(all.count >= end)
            let startSeconds: Double = Double((offset - 44) / 2) / 16_000
            #expect(tune.lineStarts[i] == startSeconds)
            let one = try tune.wave(line: i)
            #expect(one.count == 44 + length)
            let wholeLine = Data(all[offset..<end])
            let standaloneLine = Data(one.dropFirst(44))
            #expect(wholeLine == standaloneLine)
            offset = end
        }
        #expect(offset == all.count)
    }
}

@Test func localCaptionSceneBoundsAreInclusiveWithoutBorrowingAdjacentSpeech() throws {
    let speech = "We can use this practice dialogue to compare the timing of lines without changing anyone's words or adding any sound to the original conversation."
    let text = """
        WEBVTT

        00:10.000 --> 00:19.999
        \(speech)

        01:00.000 --> 01:10.000
        \(speech)

        02:00.000 --> 02:30.000
        \(speech)

        03:00.000 --> 03:30.001
        \(speech)
        """
    let result = try YouTubeCaptions(data: Data(text.utf8))
    #expect(result.cues.count == 4)
    let groups: [Range<Int>] = result.scenes.map(\.cueIndices)
    let boundaries: [Range<Int>] = [1..<2, 2..<3]
    let lengths: [Double] = result.scenes.map { $0.end - $0.start }
    #expect(groups == boundaries)
    #expect(lengths == [10, 30])
    #expect(result.cues[0].start == 10)
    #expect(result.cues[3].start == 180)
}
