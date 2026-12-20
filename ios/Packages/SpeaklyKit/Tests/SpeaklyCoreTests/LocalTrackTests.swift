import Foundation
import SpeaklyCore
@testable import SpeaklyFeatures
import Testing

@Test func localTrackRejectsInvalidInputBeforeUse() throws {
    let bad = [
        "00:62,400 --> 00:65,400\nNo.",
        "00:50 --> 00:56\nToo late.",
        "00:01 --> 00:02\n[Music] ♪",
        "00:01 --> 00:01\nZero.",
        "WEBVTT\nNo time codes."
    ]
    for input in bad {
        #expect(throws: LocalTrackError.subtitles) {
            try LocalTrack(id: UUID(), subtitles: Data(input.utf8), duration: 10, join: false)
        }
    }
    #expect(throws: LocalTrackError.duration) {
        try LocalTrack(id: UUID(), subtitles: Data(), duration: .infinity, join: false)
    }
    #expect(throws: LocalTrackError.duration) {
        try LocalTrack(id: UUID(), subtitles: Data(), duration: 7201, join: false)
    }
    #expect(throws: LocalTrackError.size) {
        try LocalTrack(id: UUID(), subtitles: Data(count: 5_000_001), duration: 10, join: false)
    }
}

@Test func localTrackPreservesSpeakerChangesAndStopsAtSentenceEnd() throws {
    let srt = """
    1
    00:00:00,350 --> 00:00:01,250
    <i>It&apos;s</i> the
    2
    00:00:01,300 --> 00:00:02,700
    right test.

    3
    00:00:03,000 --> 00:00:04,000
    Hello

    4
    00:00:04,050 --> 00:00:05,320
    - How are you?
    """
    let data = Data(("\u{FEFF}" + srt.replacingOccurrences(of: "\n", with: "\r\n")).utf8)
    let full = try LocalTrack(id: UUID(), subtitles: data, duration: 15, join: false)
    let joined = try LocalTrack(id: UUID(), subtitles: data, duration: 15, join: true)
    #expect(full.cues.count == 4)
    #expect(joined.cues.map(\.text) == ["It's the right test.", "Hello", "How are you?"])
    #expect(joined.cues.first?.start == 0.35)
    #expect(joined.cues.first?.end == 2.7)
}

@Test func localTrackVTTAllowsSettingsAndBoundsOffsets() throws {
    let vtt = "WEBVTT\n\n00:02.5 --> 00:03.250 line:80%\n<v James>Hi!\n\n00:00 --> 00:01\nWelcome."
    let track = try LocalTrack(id: UUID(), subtitles: Data(vtt.utf8), duration: 3.25, join: false)
    #expect(track.cues.map(\.text) == ["Welcome.", "Hi!"])
    #expect(track.range(index: 0, offsetTenths: -5) == (0..<0.5))
    #expect(track.range(index: 1, offsetTenths: 5) == (3..<3.25))
    #expect(track.range(index: 0, offsetTenths: -10) == nil)
    #expect(track.range(index: 0, offsetTenths: 101) == nil)
    #expect(track.range(index: -1, offsetTenths: 0) == nil)
}

@Test func localTrackSniffsContainerSignaturesRatherThanExtensionOnly() {
    let wav = Data("RIFF0000WAVEfmt ".utf8)
    #expect(LocalTrack.matchesHeader(wav, fileExtension: "WAV"))
    #expect(!LocalTrack.matchesHeader(wav, fileExtension: "mov"))
    #expect(LocalTrack.matchesHeader(Data("0000ftypmp42".utf8), fileExtension: "mp4"))
    #expect(!LocalTrack.matchesHeader(Data("0000ftypheic".utf8), fileExtension: "mp4"))
    #expect(!LocalTrack.matchesHeader(Data("#EXTM3U\n#EXTINF".utf8), fileExtension: "m4a"))
    #expect(LocalTrack.matchesHeader(Data("ID3abcdefghi".utf8), fileExtension: "mp3"))
}


@Test func localMediaPickerRejectsStaleAndCancelledTicketsWithoutChangingTheOtherSlot() {
    var picks = LocalMediaPickLedger()
    let audio = picks.start(.media)
    let firstSubtitle = picks.start(.subtitles)
    let secondSubtitle = picks.start(.subtitles)
    #expect(audio.slot == .media && secondSubtitle.slot == .subtitles)
    let oldSubtitle = picks.finish(firstSubtitle)
    let committedAudio = picks.finish(audio)
    let cancelledSubtitle = picks.finish(secondSubtitle)
    let lateCancelled = picks.finish(secondSubtitle)
    #expect(!oldSubtitle && committedAudio && cancelledSubtitle && !lateCancelled)

    let delayedAudio = picks.start(.media)
    let delayedCaptions = picks.start(.subtitles)
    picks.discardAll() // The owning view closed.
    let afterCloseAudio = picks.finish(delayedAudio)
    let afterCloseCaptions = picks.finish(delayedCaptions)
    #expect(!afterCloseAudio && !afterCloseCaptions)
}
