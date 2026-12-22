import Foundation

// A private exercise never enters the bundled catalog, progress or backup.
public enum LearningDraft {
    public static func limit(_ text: String, to units: Int) -> String {
        var room = min(1_300, max(0, units))
        var result = ""
        for character in text {
            room -= String(character).utf16.count
            if room < 0 { break }
            result.append(character)
        }
        return result
    }

    private static func clean(_ text: String, _ limit: Int) -> String {
        Self.limit(text, to: limit).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func split(_ body: String) -> [String] {
        // Mirror the punctuation fallback in src/passages.js. Keep Dr. Lee,
        // titles and decimals together; never split a UTF-16 surrogate pair.
        guard let splitter = try? NSRegularExpression(pattern: #"[\s\S]+?(?:[.!?…]+["'”’)]*(?=\s|$)|$)"#)
        else { return [body] }
        let parts = splitter.matches(in: body, range: NSRange(body.startIndex..., in: body))
            .compactMap { Range($0.range, in: body) }
            .map { String(body[$0]).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let title = #"(?i)\b(?:Mr|Mrs|Ms|Mx|Dr|Prof|Rev|Gen|Sgt|Capt|Lt|Col|Hon)\.$"#
        var lines = [String]()
        var joined = ""
        for (index, part) in parts.enumerated() {
            if !joined.isEmpty { joined += " " }
            joined += part
            if index + 1 < parts.count, parts[index + 1].first?.isLetter == true,
               part.range(of: title, options: .regularExpression) != nil { continue }
            lines.append(joined)
            joined = ""
        }
        return lines
    }

    private static func make(_ kind: LearningKind, title: LearningLabel,
                             texts: [String], tip: LearningLabel) -> LearningDeck {
        let scope = "draft:" + UUID().uuidString
        let cards = texts.enumerated().map { index, text in
            LearningCard(id: "\(scope):\(index)", text: text, vi: nil, ipa: nil, tip: tip,
                         level: nil, phrase: nil, meaning: nil, gap: nil, starter: nil, answer: nil,
                         recall: nil, goal: nil)
        }
        return LearningDeck(id: scope, kind: kind, title: title, level: nil, goals: [], cards: cards)
    }

    public static func reading(_ draft: String, wholeOnly: Bool = false) -> LearningDeck? {
        let body = clean(draft, 1_300)
        guard !body.isEmpty else { return nil }
        let lines = wholeOnly ? [] : split(body)
        return make(.reading, title: LearningLabel(vi: "Đoạn văn của bạn", en: "Your passage"),
                    texts: [body] + (lines.count > 1 ? lines : []),
                    tip: LearningLabel(vi: "Nhấn từ mang nghĩa và ngắt hơi ở dấu câu.",
                                       en: "Stress meaningful words and pause at punctuation."))
    }

    /// The stored Studio scenario is the original first prompt. Follow-ups are
    /// local and labelled as scripted; no written reply is passed to an AI.
    public static func savedConversation(_ exercise: StudioExercise) -> LearningDeck? {
        guard exercise.mode == .speaking, case let .drill(drill) = exercise.activity else { return nil }
        return make(.roleplay, title: LearningLabel(vi: exercise.title.vietnamese, en: exercise.title.english),
                    texts: [drill.instruction.english, "Could you tell me more?", "What would you do next?"],
                    tip: LearningLabel(vi: drill.tip.vietnamese + " · Câu hỏi tiếp theo có sẵn.",
                                       en: drill.tip.english + " · Follow-up questions are scripted."))
    }

    public static func roleplay(goal: String, role: String, opening: String) -> LearningDeck? {
        let goal = clean(goal, 240)
        let role = clean(role, 160)
        let opening = clean(opening, 240)
        guard !goal.isEmpty, !role.isEmpty, !opening.isEmpty else { return nil }
        let prompts = [opening, "Could you tell me a little more about that?",
                       "What would work best for you?", "Is there anything else we should consider?",
                       "What would you like to do next?"]
        return make(.roleplay, title: LearningLabel(vi: "Tình huống của bạn", en: "Your roleplay"),
                    texts: prompts, tip: LearningLabel(vi: "Đối thoại với \(role). Mục tiêu: \(goal)",
                                                       en: "Speaking with \(role). Goal: \(goal)"))
    }
}

// Only this in-memory adapter backs a draft session. No device history snapshot.
public struct LearningDraftStore: LearningStore {
    public init() {}
    public func catalog() throws -> LearningCatalog { throw PracticeError.content }
    public func progress() -> LearningProgress { LearningProgress() }
    public func save(_ state: LearningProgress) {}
}

extension LearningCard {
    /// Typed or generated by the learner, so never sent out just to hear a sample.
    public var isDraft: Bool { id.hasPrefix("draft:") }
}

extension LearningDeck {
    public var isDraft: Bool { id.hasPrefix("draft:") }
}
