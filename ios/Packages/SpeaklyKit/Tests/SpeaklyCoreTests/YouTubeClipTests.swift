import Foundation
import SpeaklyCore
import Testing

@Test func youTubeCanonicalURLDropsTrackingAndPlaylistData() throws {
    let clip = try #require(YouTubeClip("https://www.youtube.com/watch?v=AyS3gDFheVI\\&t=102s&list=abc&si=E4_j"))
    #expect(clip.id == "AyS3gDFheVI")
    #expect(clip.start == 102)
    #expect(clip.original.absoluteString == "https://www.youtube.com/watch?v=AyS3gDFheVI&t=102s")
    #expect(YouTubeClip("youtu.be/AyS3gDFheVI?t=1m42s") == clip)
    #expect(YouTubeClip("https://www.youtube-nocookie.com/embed/AyS3gDFheVI?start=102") == clip)
    #expect(YouTubeClip("https://m.youtube.com/shorts/AyS3gDFheVI?t=1h3m")?.start == 3780)
    #expect(YouTubeClip("AyS3gDFheVI")?.start == 0)
}

@Test func youTubeRejectsSpoofedHostsAmbiguousIDsAndHTML() {
    for value in [
        "https://youtube.com.invalid/watch?v=AyS3gDFheVI", "https://youtube.com@other.invalid/watch?v=AyS3gDFheVI",
        "http://youtu.be/AyS3gDFheVI", "https://youtu.be:443/AyS3gDFheVI", "file:///tmp/test",
        "https://www.youtube.com/watch?v=AyS3gDFheVI&v=AAAAAAAAAAA", "youtu.be/AyS3gDFheVI/other",
        "https://youtu.be/AyS3gDFheVI?t=1s2", "youtu.be/AyS3gDFheVI?t=2&start=1",
        "youtu.be/AyS3gDFheVI?t=100000000000000000000", "youtu.be/AyS3gDFheVI?t=1#https://example.org/",
        "youtu.be/AyS3gDFheVI?origin=abc", "youtu.be/%41yS3gDFheVI", "AyS3gDFheV<", "A<script>x</script>",
        String(repeating: "x", count: 2049)
    ] {
        #expect(YouTubeClip(value) == nil)
    }
}

@Test func youTubeReferrerTracksInstalledIdentifier() {
    #expect(YouTubeClip.origin(installedID: "org.Speakly.iOS-12")?.absoluteString == "https://org.speakly.ios-12/")
    for value in [nil, "", "org..app", ".org", "org.speakly/path", "org.app#q", "org.app:80", "org.unsafe@host"] as [String?] {
        #expect(YouTubeClip.origin(installedID: value) == nil)
    }
}
