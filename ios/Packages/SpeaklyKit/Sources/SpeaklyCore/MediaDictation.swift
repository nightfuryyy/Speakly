import Foundation

/// Word alignment, not pronunciation scoring. Same costs and tie order as web dictation.
public struct MediaDictation: Equatable, Sendable {
    public enum Kind: UInt8, Sendable {
        case correct, wrong, missing, extra
    }
    public struct Edit: Equatable, Sendable {
        public let kind: Kind
        public let expected, actual: String?
        /// Position in the reference, so a repeated word marks only the one that was missed.
        public var referenceIndex: Int?
    }
    public let score: Int
    public let edits: [Edit]
    public var corrections: [Edit] { edits.filter { $0.kind != .correct } }

    public static let maximumAnswerBytes = 4096
    private static let wordExpression = try? NSRegularExpression(pattern: #"[\p{L}\p{N}]+(?:['’‘ʼ][\p{L}\p{N}]+)*"#)

    /// An empty answer can be compared to reveal a transcript, but is not a submission.
    public static func containsWords(_ text: String) -> Bool {
        guard text.utf8.count <= maximumAnswerBytes else { return false }
        let normalized = text.precomposedStringWithCompatibilityMapping
        return wordExpression?.firstMatch(in: normalized, range: NSRange(normalized.startIndex..., in: normalized)) != nil
    }

    static func words(_ raw: String) -> [String] {
        let text = raw.precomposedStringWithCompatibilityMapping
        guard let expression = wordExpression else { return [] }
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            guard let range = Range($0.range, in: text) else { return nil }
            return String(text[range])
        }
    }

    /// Words with the punctuation around them, for showing a line rather than scoring it.
    static func display(_ raw: String) -> [(before: String, word: String, after: String)] {
        let text = raw.precomposedStringWithCompatibilityMapping
        guard let expression = wordExpression else { return [] }
        let ranges = expression.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text) }
        return ranges.indices.map { i in
            // Only marks that touch the word: "word," goes with the word before, and an opening
            // quote after a space with the word that follows it. A lone dash belongs to neither.
            let before = text[(i == 0 ? text.startIndex : ranges[i - 1].upperBound)..<ranges[i].lowerBound]
            let after = text[ranges[i].upperBound..<(i + 1 < ranges.count ? ranges[i + 1].lowerBound : text.endIndex)]
            let opens = i == 0 || before.contains(where: \.isWhitespace)
                ? before.reversed().prefix { !$0.isWhitespace }.reversed() : []
            return (String(opens), String(text[ranges[i]]), String(after.prefix { !$0.isWhitespace }))
        }
    }

    public static func wordCount(_ text: String) -> Int { words(text).count }

    /// Content only, never a copy of anything the learner typed.
    public static func hint(_ reference: [String], focusing positions: [Int]) -> [String] {
        let focused = Set(positions)
        var offset = 0
        return reference.map { line in
            let tokens = words(line)
            return tokens.enumerated().map { index, word in
                let current = offset
                offset += 1
                return offset.isMultiple(of: 3) || focused.contains(current) || word.count >= 7
                    || (tokens.count < 3 && index == 0) ? "____" : word
            }.joined(separator: " ")
        }
    }

    static func normalized(_ text: String) -> String {
        let lower = text.lowercased().filter { !"'’‘ʼ".contains($0) }
        return lower == "travelling" ? "traveling" : lower
    }

    /// The same safe reference bounds as scoring, without evaluating a learner's answer.
    public static func supports(_ reference: [String]) -> Bool {
        guard reference.count <= 16, reference.allSatisfy({ $0.utf8.count <= 2_048 }) else { return false }
        let count = reference.reduce(0) { $0 + words($1).count }
        return (1...256).contains(count)
    }

    /// Reject oversized paste rather than truncating it into a false perfect answer.
    public static func check(_ reference: [String], answer: String) throws -> Self {
        guard reference.count <= 16, answer.utf8.count <= maximumAnswerBytes,
              reference.allSatisfy({ $0.utf8.count <= 2_048 }) else { throw PracticeError.content }
        let expected = reference.flatMap(words)
        let actual = words(answer)
        guard !expected.isEmpty, expected.count <= 256, actual.count <= 512 else {
            throw PracticeError.content
        }
        let x = expected.map(normalized)
        let y = actual.map(normalized)
        let width = y.count + 1
        let cost = min(x.count, y.count) + 1
        var row = (0...y.count).map { $0 * cost }
        var path = [Kind](repeating: .correct, count: (x.count + 1) * width)
        for a in x.indices {
            let i = a + 1
            var next = [Int](repeating: 0, count: width)
            next[0] = i * cost
            for b in y.indices {
                let j = b + 1
                let equal = x[a] == y[b]
                let diagonal = row[b] + (equal ? -1 : cost)
                let missing = row[j] + cost
                let extra = next[b] + cost
                let value = min(diagonal, missing, extra)
                next[j] = value
                path[i * width + j] = value == diagonal
                    ? (equal ? .correct : .wrong) : (value == missing ? .missing : .extra)
            }
            row = next
        }
        var i = x.count
        var j = y.count
        var reversed: [Edit] = []
        var errors = 0
        while i > 0 || j > 0 {
            let kind: Kind = i == 0 ? .extra : (j == 0 ? .missing : path[i * width + j])
            if kind != .correct { errors += 1 }
            if kind != .extra { i -= 1 }
            if kind != .missing { j -= 1 }
            reversed.append(Edit(kind: kind, expected: kind == .extra ? nil : expected[i],
                                 actual: kind == .missing ? nil : actual[j],
                                 referenceIndex: kind == .extra ? nil : i))
        }
        let fraction = Double(errors) / Double(max(1, x.count, y.count))
        return Self(score: Int((100 * (1 - fraction)).rounded()), edits: reversed.reversed())
    }
}
