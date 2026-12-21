import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import SpeaklyCore
@testable import SpeaklyServices
import Testing

private let sampleGoogle = "AQ." + "captionOnly"
private let sampleGroq = "gsk_" + "captionOnly"

private actor CaptionHTTP: AIHTTPTransport {
    private var replies: [AIHTTPReply]
    private(set) var bodies: [[String: Any]] = []
    private(set) var paths: [String] = []
    private(set) var hosts: [String] = []
    init(_ replies: [AIHTTPReply]) { self.replies = replies }
    func send(_ request: URLRequest) async throws -> AIHTTPReply {
        hosts.append(request.url?.host ?? "")
        paths.append(request.url?.path ?? "")
        let body = (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data())) as? [String: Any]
        bodies.append(body ?? [:])
        guard !replies.isEmpty else { throw AIFailure(.schema) }
        return replies.removeFirst()
    }
    func count() -> Int { paths.count }
    func first() -> (host: String, path: String, body: String) {
        let data = (try? JSONSerialization.data(withJSONObject: bodies.first ?? [:], options: [.sortedKeys])) ?? Data()
        return (hosts.first ?? "", paths.first ?? "", String(decoding: data, as: UTF8.self))
    }
}

private func gemini(_ text: String, status: Int = 200) -> AIHTTPReply {
    let payload: [String: Any] = ["candidates": [["content": ["parts": [["text": text]]]]]]
    let data = (try? JSONSerialization.data(withJSONObject: payload)) ?? Data()
    return AIHTTPReply(status: status, data: data, retryAfter: nil)
}

private func captionAI(_ transport: CaptionHTTP, primary: AIVendor = .gemini) async throws -> PersonalAI {
    let ai = PersonalAI(transport: transport, clock: AIClockFixture())
    func apply(_ change: AIChange) async throws {
        let state = await ai.snapshot()
        _ = try await ai.apply(change, revision: state.revision)
    }
    try await apply(.add(vendor: .gemini, secret: AISecret(sampleGoogle), confirmed: true, base: "", model: ""))
    try await apply(.add(vendor: .groq, secret: AISecret(sampleGroq), confirmed: true, base: "", model: ""))
    try await apply(.enabled(true))
    try await apply(.textFallback(true))
    if primary != .gemini { try await apply(.primary(primary)) }
    return ai
}

@Test func youTubeAICaptionsShiftValidRowsAndRenderImportableVTT() throws {
    let output = #"""
    {"rows":[
      {"start":3.5,"end":5,"text":"Second line"},
      {"start":0.25,"end":2.4,"text":"First\nline --> here"},
      {"start":-1,"end":2,"text":"before"},
      {"start":4,"end":3,"text":"backwards"},
      {"start":100,"end":121,"text":"past the excerpt"},
      {"start":true,"end":2,"text":"boolean"},
      {"start":1,"end":2,"text":"   "},
      {"start":1,"end":2,"text":7}
    ]}
    """#
    let vtt = try YouTubeAICaptions.webVTT(fromModelOutput: output, start: 3_600)
    #expect(vtt == """
    WEBVTT

    1
    01:00:00.250 --> 01:00:02.400
    First line here

    2
    01:00:03.500 --> 01:00:05.000
    Second line

    """)
    let captions = try YouTubeCaptions(data: Data(vtt.utf8))
    #expect(captions.cues.map(\.text) == ["First line here", "Second line"])
    #expect(captions.cues.first?.start == 3_600.25)
}

@Test func youTubeAICaptionsRejectMalformedEmptyAndOutOfRangeReplies() {
    #expect(throws: YouTubeAICaptions.Failure.format) { try YouTubeAICaptions.webVTT(fromModelOutput: "no json", start: 0) }
    #expect(throws: YouTubeAICaptions.Failure.format) { try YouTubeAICaptions.webVTT(fromModelOutput: #"{"lines":[]}"#, start: 0) }
    #expect(throws: YouTubeAICaptions.Failure.noSpeech) { try YouTubeAICaptions.webVTT(fromModelOutput: #"{"rows":[]}"#, start: 0) }
    #expect(throws: YouTubeAICaptions.Failure.format) {
        try YouTubeAICaptions.webVTT(fromModelOutput: #"{"rows":[{"start":0,"end":1,"text":"a"}]}"#, start: -1)
    }
    let last = Int(YouTubeCaptions.ceiling) - YouTubeAICaptions.window
    #expect(YouTubeAICaptions.validStart(last))
    #expect(!YouTubeAICaptions.validStart(last + 1))
    let many = (0..<400).map { #"{"start":\#($0 % 100),"end":\#($0 % 100 + 1),"text":"w\#($0)"}"# }
    let capped = try? YouTubeAICaptions.webVTT(fromModelOutput: #"{"rows":["# + many.joined(separator: ",") + "]}", start: 0)
    #expect(capped?.components(separatedBy: " --> ").count == YouTubeAICaptions.maxRows + 1)
}

@Test func youTubeAICaptionsSendOnlyTheVideoAndExcerptToGemini() async throws {
    let reply = gemini(#"{"rows":[{"start":1,"end":2.5,"text":"Hello there."}]}"#)
    let transport = CaptionHTTP([reply])
    let ai = try await captionAI(transport, primary: .groq)
    let clip = try #require(YouTubeClip("https://youtu.be/dQw4w9WgXcQ?t=90"))
    let revision = await ai.snapshot().revision
    let vtt = try await ai.youtubeCaptions(for: clip, start: 90, revision: revision)
    #expect(vtt.contains("00:01:31.000 --> 00:01:32.500\nHello there."))
    let sent = await transport.first()
    #expect(sent.host == "generativelanguage.googleapis.com")
    #expect(sent.path.hasSuffix(":generateContent"))
    #expect(sent.body.contains(#""fileUri":"https:\/\/www.youtube.com\/watch?v=dQw4w9WgXcQ""#))
    #expect(sent.body.contains(#""startOffset":"90s""#) && sent.body.contains(#""endOffset":"210s""#))
    #expect(!sent.body.contains(sampleGoogle) && !sent.body.contains(sampleGroq) && !sent.body.contains("inlineData"))
}

@Test func youTubeAICaptionsNeverFallBackAfterGeminiFails() async throws {
    let transport = CaptionHTTP([gemini("{}", status: 503), gemini("{}", status: 503)])
    let ai = try await captionAI(transport)
    let clip = try #require(YouTubeClip("https://www.youtube.com/watch?v=dQw4w9WgXcQ"))
    let revision = await ai.snapshot().revision
    await #expect(throws: AIFailure.self) { _ = try await ai.youtubeCaptions(for: clip, start: 0, revision: revision) }
    #expect(await transport.count() == 1)
    #expect(await transport.first().host == "generativelanguage.googleapis.com")

    let empty = CaptionHTTP([gemini(#"{"rows":[]}"#)])
    let quiet = try await captionAI(empty)
    let next = await quiet.snapshot().revision
    await #expect(throws: YouTubeAICaptions.Failure.noSpeech) {
        _ = try await quiet.youtubeCaptions(for: clip, start: 0, revision: next)
    }
    await #expect(throws: AIFailure.self) { _ = try await quiet.youtubeCaptions(for: clip, start: -5, revision: next) }
}
