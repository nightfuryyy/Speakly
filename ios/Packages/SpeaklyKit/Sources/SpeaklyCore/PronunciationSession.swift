import Foundation

/// A selection is not evidence of a pronunciation error. Answers only become
/// available after a successful completed playback, never on tap or cancellation.
public struct ContrastSession: Sendable {
    public private(set) var missed: [String] = []
    public private(set) var heard = false
    public private(set) var chosen: Int?
    public private(set) var target: Int
    public private(set) var roundID: String

    public init(roundID: String, target: Int) {
        self.roundID = roundID
        self.target = target == 1 ? 1 : 0
    }

    public mutating func start(roundID: String, target: Int) {
        self.roundID = roundID
        self.target = target == 1 ? 1 : 0
        heard = false
        chosen = nil
    }

    public mutating func finishedPlayback(for id: String) {
        if id == roundID { heard = true }
    }

    @discardableResult
    public mutating func choose(_ side: Int) -> Bool? {
        guard heard, chosen == nil, side == 0 || side == 1 else { return nil }
        chosen = side
        missed.removeAll { $0 == roundID }
        if side != target { missed.append(roundID) }
        return side == target
    }
}

public struct SentencePractice: Sendable {
    public private(set) var answers = [String: Int]()
    public init() {}

    public mutating func choose(_ option: Int, for row: PronunciationCatalog.Drill) {
        guard answers[row.id] == nil, row.options.contains(where: { $0.value == option }) else { return }
        answers[row.id] = option
    }

    /// Keep each group's results independent while changing level filters.
    public func next(in rows: [PronunciationCatalog.Drill], after index: Int) -> String? {
        guard rows.indices.contains(index) else { return nil }
        for offset in 1...rows.count {
            let row = rows[(index + offset) % rows.count]
            if answers[row.id] == nil { return row.id }
        }
        return nil
    }

    public mutating func clear(_ rows: [PronunciationCatalog.Drill]) {
        for row in rows { answers.removeValue(forKey: row.id) }
    }
}
