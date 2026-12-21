import Foundation

/// Live conversation turns use the shared text route, which always asks providers for JSON.
/// The model is asked for one `reply` field; this reads it back.
public enum LiveReply {
    public static let system = "Have a natural English practice conversation. Respond in one short sentence, then ask one relevant follow-up question. Plain English inside the value. Return only JSON {\"reply\":\"...\"}."

    /// The `reply` string, or the plain text when a provider ignored the format; nil for anything else.
    public static func text(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = trimmed.firstIndex(of: "{"), let end = trimmed.lastIndex(of: "}"), start < end {
            guard let object = try? JSONSerialization.jsonObject(with: Data(trimmed[start...end].utf8)) as? [String: Any],
                  let value = object["reply"] as? String else { return nil }
            let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : String(text.prefix(1000))
        }
        guard !trimmed.isEmpty, !trimmed.hasPrefix("["), !trimmed.hasPrefix("\"") else { return nil }
        return String(trimmed.prefix(1000))
    }
}
