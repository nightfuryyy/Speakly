import Foundation
import SpeaklyCore
import Testing

@Test func youTubeCaptionGroupsKeepContiguousCuesAndCoverLaterTimestamps() throws {
    let text = """
    WEBVTT

    00:02.000 --> 00:06.800
    Could you help me find the right gate?

    00:07.100 --> 00:13.900
    Yes, go left at the cafe.

    00:14.000 --> 00:20.000
    Great. I'll see you by the information desk.

    00:24.000 --> 00:25.000
    [Music] ♪

    02:19.100 --> 02:25.100 line:85%
    When is the interview for the design role?

    02:25.900 --> 02:33.200
    On Thursday morning at ten, if that works for you.
    """
    let captions = try YouTubeCaptions(data: Data(text.utf8))
    #expect(captions.cues.count == 5)
    #expect(captions.scenes.count == 2)
    let cueGroups: [Range<Int>] = captions.scenes.map(\.cueIndices)
    let expectedGroups: [Range<Int>] = [0..<3, 3..<5]
    #expect(cueGroups == expectedGroups)
    #expect(captions.scenes.map(\.start) == [2, 139.1])
    #expect(captions.scenes.map(\.end) == [20, 153.2])
}

@Test func youTubeCaptionShortFragmentsAreStillAvailableWithoutFalseScene() throws {
    let text = """
    1
    00:00:00,500 --> 00:00:05,000
    The quick answer is we have a train to catch.

    2
    00:00:15,100 --> 00:00:20,000
    No, that train only runs on Wednesday and Thursday.
    """
    let captions = try YouTubeCaptions(data: Data(text.utf8))
    #expect(captions.cues.count == 2)
    #expect(captions.scenes.isEmpty)
}

@Test func youTubeCaptionsDropVTTNotesMarkupAndExactDuplicateOnly() throws {
    let text = """
    WEBVTT

    NOTE this is not a caption
    00:00:00.100 --> 00:00:14.250
    Skip that note.

    03:20:15.000 --> 03:20:22.000
    <v Speaker>We need to <i>schedule</i> an interview.</v>

    03:20:15.000 --> 03:20:22.000
    We need to schedule an interview.

    03:20:22.800 --> 03:20:32.000
    Yes, should we schedule it for after lunch?
    """
    let captions = try YouTubeCaptions(data: Data(text.utf8))
    #expect(captions.cues.map(\.text) == ["We need to schedule an interview.", "Yes, should we schedule it for after lunch?"])
    #expect(captions.cues.map(\.start) == [12_015, 12_022.8])
    #expect(captions.scenes.map(\.cueIndices) == [0..<2])
}

@Test func youTubeCaptionsStayWithinThirtySecondsAndDoNotOverlap() throws {
    func clock(_ value: Int) -> String { String(format: "%02d:%02d", value / 60, value % 60) }
    let text = (0..<20).map { idx -> String in
        let start = idx * 3
        return "\(clock(start)) --> \(clock(start + 3))\n"
            + "Here is another practice line for our discussion."
    }.joined(separator: "\n\n")
    let captions = try YouTubeCaptions(data: Data(text.utf8))
    #expect(captions.scenes.count >= 2)
    let inRange = captions.scenes.allSatisfy { (10...30).contains($0.end - $0.start) }
    let adjacentScenes = zip(captions.scenes, captions.scenes.dropFirst())
    let noOverlap = adjacentScenes.allSatisfy { a, b in a.end <= b.start }
    let includedCues = captions.scenes.flatMap { Array($0.cueIndices) }
    let expectedCues = Array(captions.cues.indices)
    #expect(inRange)
    #expect(noOverlap)
    #expect(includedCues == expectedCues)
}

@Test func youTubeCaptionAlignmentDoesNotSeekBeforeZeroOrBeyondCeiling() {
    #expect(YouTubeCaptions.seek(start: 102.125, offsetTenths: 3)?.milliseconds == 102_425)
    #expect(YouTubeCaptions.seek(start: 2, offsetTenths: -6)?.milliseconds == 1400)
    #expect(YouTubeCaptions.seek(start: 0.1, offsetTenths: -4) == nil)
    #expect(YouTubeCaptions.seek(start: 86_399, offsetTenths: 12) == nil)
    #expect(YouTubeCaptions.seek(start: 102, offsetTenths: 101) == nil)
    #expect(YouTubeCaptions.seek(start: .nan, offsetTenths: 0) == nil)
}

@Test func youTubeCaptionInputIsBoundedAndMalformedDataFailsClosed() {
    #expect(throws: LocalTrackError.size) {
        try YouTubeCaptions(data: Data(count: YouTubeCaptions.subtitleBytes + 1))
    }
    #expect(throws: LocalTrackError.subtitles) {
        try YouTubeCaptions(data: Data([0x00, 0xff]))
    }
    #expect(throws: LocalTrackError.subtitles) {
        try YouTubeCaptions(data: Data("WEBVTT\n\n[Only music]".utf8))
    }
}
