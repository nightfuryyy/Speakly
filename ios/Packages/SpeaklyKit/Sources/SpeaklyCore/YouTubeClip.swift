import Foundation

/// Extract only an ASCII video ID and optional time. No pasted URL reaches the player.
public struct YouTubeClip: Sendable, Equatable {
    public let id: String
    public let start: Int
    public let original: URL

    public init?(_ input: String) {
        guard input.utf8.count <= 2048 else { return nil }
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\&", with: "&")
        let candidate: String
        var offset = 0
        if Self.validID(text) {
            candidate = text
        } else {
            guard text.utf8.allSatisfy({ (33...126).contains($0) }),
                  !text.contains("#"), !text.contains("%"), !text.contains("@"), !text.contains("\\") else {
                return nil
            }
            let address = text.hasPrefix("https://") ? String(text.dropFirst(8)) : text
            let pathAndQuery = address.split(separator: "?", omittingEmptySubsequences: false)
            guard pathAndQuery.count == 1 || pathAndQuery.count == 2 else { return nil }
            let path = pathAndQuery[0].split(separator: "/", omittingEmptySubsequences: false)
            guard path.count >= 2 else { return nil }
            let host = path[0].lowercased()
            var query = [String: String]()
            if pathAndQuery.count == 2 {
                for item in pathAndQuery[1].split(separator: "&", omittingEmptySubsequences: false) {
                    let pair = item.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                    guard pair.count == 2, !pair[1].isEmpty else { return nil }
                    let key = String(pair[0])
                    guard ["t", "start", "v", "si", "feature", "list", "index", "pp", "ab_channel"].contains(key),
                          query[key] == nil, pair[1].utf8.allSatisfy(Self.identifierByte) else { return nil }
                    query[key] = String(pair[1])
                }
            }
            if host == "youtu.be" {
                guard path.count == 2, query["v"] == nil else { return nil }
                candidate = String(path[1])
            } else {
                let standard = ["youtube.com", "www.youtube.com", "m.youtube.com", "music.youtube.com"].contains(host)
                let privateHost = ["youtube-nocookie.com", "www.youtube-nocookie.com"].contains(host)
                guard standard || (privateHost && path[1] == "embed") else { return nil }
                if path.count == 2 && path[1] == "watch", let key = query["v"] {
                    candidate = key
                } else {
                    guard path.count == 3, ["embed", "shorts", "live"].contains(String(path[1])),
                          query["v"] == nil else { return nil }
                    candidate = String(path[2])
                }
            }
            guard query["t"] == nil || query["start"] == nil else { return nil }
            if let time = query["t"] ?? query["start"] {
                guard let position = Self.timestamp(time) else { return nil }
                offset = position
            }
        }
        let suffix = offset == 0 ? "" : "&t=\(offset)s"
        guard Self.validID(candidate),
              let safe = URL(string: "https://www.youtube.com/watch?v=" + candidate + suffix) else { return nil }
        id = candidate
        start = offset
        original = safe
    }

    private static func identifierByte(_ byte: UInt8) -> Bool {
        (65...90).contains(byte) || (97...122).contains(byte) || (48...57).contains(byte) || byte == 45 || byte == 95
    }

    private static func validID(_ text: String) -> Bool {
        text.utf8.count == 11 && text.utf8.allSatisfy(identifierByte)
    }

    private static func timestamp(_ value: String) -> Int? {
        guard (1...15).contains(value.utf8.count) else { return nil }
        var seconds = 0
        var digits: Int?
        var last = 3601
        for byte in value.utf8 {
            if (48...57).contains(byte) {
                let count = (digits ?? 0) * 10 + Int(byte - 48)
                guard count <= 86_400 else { return nil }
                digits = count
                continue
            }
            let multiplier: Int
            switch byte {
            case 104: multiplier = 3600
            case 109: multiplier = 60
            case 115: multiplier = 1
            default: return nil
            }
            guard let number = digits, multiplier < last else { return nil }
            seconds += number * multiplier
            last = multiplier
            digits = nil
        }
        if let digits {
            guard last > 1 else { return nil }
            seconds += digits
        }
        return seconds <= 86_400 ? seconds : nil
    }

    /// Use the actual OS-installed app ID as the HTML origin, including after re-signing.
    public static func origin(installedID: String?) -> URL? {
        guard let name = installedID?.lowercased(), name.utf8.count <= 253 else { return nil }
        let labels = name.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy({ label in
            (1...63).contains(label.utf8.count) && label.first != "-" && label.last != "-"
                && label.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }
        }), let origin = URL(string: "https://" + name + "/"), origin.host == name else { return nil }
        return origin
    }
}
