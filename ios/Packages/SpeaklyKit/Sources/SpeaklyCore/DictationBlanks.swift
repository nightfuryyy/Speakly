import Foundation

/// A lighter dictation: a few words of the line are taken out and offered back as choices.
/// It never touches full-dictation scores or the list of mistakes to review.
public struct DictationBlanks: Equatable, Sendable {
    public enum Piece: Equatable, Sendable {
        /// A word with its punctuation, or punctuation beside a gap.
        case word(String)
        /// An index into `answers`.
        case blank(Int)
    }

    public static let limit = 8
    public let lines: [[Piece]]
    public let answers: [String]
    /// Every answer once, in alphabetical order, so position gives nothing away.
    public let choices: [Int]

    /// `focusing` holds the word positions missed last time; those become the blanks.
    public init?(_ reference: [String], focusing: [Int] = []) {
        guard MediaDictation.supports(reference) else { return nil }
        let words = reference.map(MediaDictation.words)
        let flat = words.flatMap { $0 }
        var chosen = Set(focusing.filter(flat.indices.contains).prefix(Self.limit))
        if chosen.isEmpty {
            // Longer words carry the meaning and are worth listening for. Spread them out.
            let long = flat.indices.filter { flat[$0].count >= 4 }
            let pool = long.isEmpty ? Array(flat.indices) : long
            let count = min(Self.limit, pool.count, max(1, (flat.count + 2) / 4))
            chosen = Set((0..<count).map { pool[$0 * pool.count / count] })
        }
        var position = 0
        var taken: [String] = []
        lines = reference.map { line in
            MediaDictation.display(line).flatMap { item -> [Piece] in
                defer { position += 1 }
                guard chosen.contains(position) else { return [.word(item.before + item.word + item.after)] }
                taken.append(item.word)
                return [item.before.isEmpty ? nil : .word(item.before), .blank(taken.count - 1),
                        item.after.isEmpty ? nil : .word(item.after)].compactMap { $0 }
            }
        }
        answers = taken
        choices = taken.indices.sorted {
            let order = taken[$0].localizedCaseInsensitiveCompare(taken[$1])
            return order == .orderedSame ? $0 < $1 : order == .orderedAscending
        }
    }

    /// Blanks whose chosen word is absent or wrong. Equal words are interchangeable.
    public func mistakes(_ filled: [Int: Int]) -> Set<Int> {
        Set(answers.indices.filter { blank in
            guard let choice = filled[blank], answers.indices.contains(choice) else { return true }
            return MediaDictation.normalized(answers[choice]) != MediaDictation.normalized(answers[blank])
        })
    }
}
