import SpeaklyCore
import Testing

@Test func liveReplyReadsTheReplyFieldAndRejectsOtherJSON() {
    #expect(LiveReply.text(#"{"reply":" Nice! What did you eat? "}"#) == "Nice! What did you eat?")
    #expect(LiveReply.text("```json\n{\"reply\":\"Sounds fun.\"}\n```") == "Sounds fun.")
    #expect(LiveReply.text("Plain sentence from a provider.") == "Plain sentence from a provider.")
    #expect(LiveReply.text(#"{"answer":"x"}"#) == nil)
    #expect(LiveReply.text(#"{"reply":"   "}"#) == nil)
    #expect(LiveReply.text(#"["x"]"#) == nil)
    #expect(LiveReply.text("   ") == nil)
    #expect(LiveReply.text(#"{"reply":""# + String(repeating: "a", count: 2_000) + #""}"#)?.count == 1_000)
    #expect(LiveReply.system.contains(#"{"reply""#))
}
