import Foundation

/// Strict, display-only projection. Do not pass top-level row data, unknown
/// metadata, network addresses, audio paths, or untrusted IDs through to views.
enum CurriculumAdapter {
    typealias Object = CurriculumPage.Record
    enum Projection {
        case decks([LearningDeck])
        case track(InterviewTrack)
        case vocabulary(group: LearningDeck, item: LearningCard)
        case pronunciation(PublicPronunciation)
        case film(MediaLibrary.Film)
        case dialogue(PublicDialogue)
        case song(MediaLibrary.Song)
        case watch(MediaLibrary.Watch)
    }

    static func text(_ any: Any?, limit: Int = 1_300) throws -> String {
        guard let value = any as? String, value.utf16.count <= limit,
              !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !value.unicodeScalars.contains(where: { $0.properties.generalCategory == .control ||
                  $0.properties.generalCategory == .format }),
              value.range(of: #"[<>]|(?:https?|ftp|blob|data|mysql|file|javascript):|drive\.google\.com"#,
                           options: [.regularExpression, .caseInsensitive]) == nil
        else { throw PublicCurriculumError.invalidPage }
        return value
    }

    static func list<T>(_ raw: Any?, min: Int = 1, max: Int = 96) throws -> [T] {
        guard let values = raw as? [T], values.count >= min, values.count <= max
        else { throw PublicCurriculumError.invalidPage }
        return values
    }

    private static func label(_ vi: String, _ known: LearningLabel? = nil) -> LearningLabel {
        if let known, known.vi == vi { return known }
        return LearningLabel(vi: vi, en: vi)
    }

    private static func card(_ id: String, _ prompt: String, vi: String? = nil, ipa: String? = nil,
                             tip: LearningLabel? = nil, level: String? = nil, phrase: String? = nil,
                             meaning: String? = nil, gap: String? = nil, starter: String? = nil,
                             answer: String? = nil, recall: String? = nil, goal: String? = nil) -> LearningCard {
        LearningCard(id: id, text: prompt, vi: vi, ipa: ipa, tip: tip, level: level, phrase: phrase,
                     meaning: meaning, gap: gap, starter: starter, answer: answer, recall: recall, goal: goal)
    }

    static func project(_ kind: CurriculumKind, id: String, item: Object,
                        offline: LearningCatalog, pronunciation: PronunciationCatalog? = nil) throws -> Projection {
        let slug = String(id.dropFirst(kind.rawValue.count + 1))
        if let nestedID = item["id"], !(nestedID is NSNull), nestedID as? String != slug {
            throw PublicCurriculumError.invalidPage
        }
        let deckID = kind == .situation ? "routine:" + slug : id
        let bundled = offline.decks.first { $0.id == deckID }
        func value(_ field: String) throws -> String { try text(item[field]) }
        func title(_ field: String = "title") throws -> LearningLabel {
            try label(text(item[field], limit: 240), bundled?.title)
        }
        func level() throws -> String { try text(item["level"], limit: 36) }
        switch kind {
        case .topic:
            _ = try value("role")
            let rows: [[String]] = try list(item["lines"])
            let name = try title("name")
            let difficulty = try level()
            let questions: [Object] = try list(item["questions"], max: rows.count)
            if let bundled {
                guard rows.map({ $0.first ?? "" }) == bundled.cards.map(\.text)
                else { throw PublicCurriculumError.invalidPage }
            } else if (0..<22).contains(where: { id == "topic:topic-\($0)" }) {
                // Never fabricate one of the legacy clip or bookmark slots.
                throw PublicCurriculumError.invalidPage
            }
            let lines = try rows.enumerated().map { i, row -> LearningCard in
                guard row.count == 4 else { throw PublicCurriculumError.invalidPage }
                return try card(id + ":\(i)", text(row[0]), vi: text(row[2]), ipa: text(row[1]),
                                tip: label(text(row[3]), bundled?.cards[i].tip))
            }
            let replies = try questions.enumerated().map { i, q -> LearningCard in
                guard let index = CurriculumPage.number(q["hint"], to: lines.count - 1)
                else { throw PublicCurriculumError.invalidPage }
                return try card(id + ":q\(i)", text(q["en"]), vi: text(q["vi"]), answer: lines[index].text)
            }
            return .decks([
                LearningDeck(id: id, kind: .topic, title: name, level: difficulty,
                             goals: bundled?.goals ?? [], cards: lines),
                LearningDeck(id: "reply:" + id, kind: .reply, title: name, level: difficulty,
                             goals: bundled?.goals ?? [], cards: replies)
            ])

        case .passage:
            let rows: [String] = try list(item["lines"])
            guard rows.joined(separator: " ").utf16.count <= 1_300 else { throw PublicCurriculumError.overLimit }
            let tip = try label(value("tip"), bundled?.cards.first?.tip)
            var cards = try rows.enumerated().map { i, row in
                try card(id + ":\(i)", text(row), tip: tip)
            }
            if let bundled, bundled.cards.dropLast().map(\.text) == rows,
               let check = bundled.cards.last, check.answer != nil { cards.append(check) }
            return try .decks([LearningDeck(id: id, kind: .reading, title: title(), level: level(),
                                           goals: [], cards: cards)])

        case .lesson:
            let category: String?
            if let value = item["category"], !(value is NSNull) { category = try text(value, limit: 100) }
            else { category = bundled?.studyCategory }
            var difficulty: String?
            if let raw = item["level"], !(raw is NSNull) { difficulty = try level() }
            let q = try value("question")
            let model = try value("text")
            let old = bundled?.cards.map(\.text) == [q, model] ? bundled?.cards : nil
            let cards = try [
                card(id + ":ask", q, vi: old?.first?.vi, starter: old?.first?.starter, answer: model),
                card(id + ":model", model, vi: old?.last?.vi, tip: label(value("tip"), old?.last?.tip),
                     phrase: value("phrase"), meaning: value("meaning"))
            ]
            return try .decks([LearningDeck(id: id, kind: .speaking, title: title(), level: difficulty ?? "B1",
                                           goals: [], cards: cards, studyCategory: category)])

        case .situation:
            _ = try value("role")
            _ = try value("category")
            let line = try value("line")
            let question = try value("question")
            let tip = try value("tip")
            let focus = try value("phrase")
            let cue = line.localizedCaseInsensitiveContains(focus)
                ? label(tip, bundled?.cards.dropFirst().first?.tip)
                : LearningLabel(vi: "Tách một cụm ngắn rồi đọc lại cả câu.",
                                en: "Repeat a short phrase, then say the whole sentence.")
            let cards = try [
                card(deckID + ":listen", value("text"), recall: value("recall")),
                card(deckID + ":record", line, tip: cue),
                card(deckID + ":respond", question, starter: value("starter"), answer: value("answer"),
                     goal: value("goal")),
                card(deckID + ":schedule", question)
            ]
            return try .decks([LearningDeck(id: deckID, kind: .routine, title: title(),
                                           level: level(), goals: [], cards: cards)])

        case .interview:
            guard item["id"] as? String == slug else { throw PublicCurriculumError.invalidPage }
            let questions: [Object] = try list(item["questions"], min: 6)
            let name = try text(item["title"], limit: 240)
            let old = InterviewTrack.bundled.first { $0.id == slug && $0.title == name }
            let prompts = try questions.map { q in
                let question = try text(q["en"])
                let hint = try text(q["tip"])
                let tipEN = old?.questions.first { $0.en == question && $0.tip == hint }?.tipEN
                return try InterviewPrompt(en: question, vi: text(q["vi"]), tip: hint,
                                           tipEN: tipEN, example: text(q["example"]))
            }
            return .track(InterviewTrack(id: slug, title: name, titleEN: old?.titleEN, questions: prompts))

        case .vocabulary:
            let group = try value("topic")
            let term = try text(item["term"], limit: 140)
            let example = try value("example")
            let band = try level()
            guard item["id"] as? String == slug, !slug.contains("_"), slug.hasPrefix(group + "-"),
                  ["B1", "B2"].contains(band),
                  let deck = offline.decks.first(where: { $0.kind == .vocabulary && $0.id == "vocabulary:" + group }),
                  let match = example.range(of: term, options: .caseInsensitive),
                  example[match.upperBound...].range(of: term, options: .caseInsensitive) == nil
            else { throw PublicCurriculumError.invalidPage }
            let gap = example.replacingCharacters(in: match, with: "_____")
            let note = try LearningLabel(vi: value("noteVi"), en: value("noteEn"))
            let entry = try card(id, example, vi: value("exampleVi"), tip: note, level: band, phrase: term,
                                meaning: value("meaningVi"), gap: gap)
            return .vocabulary(group: deck, item: entry)
        case .film, .dialogue, .song, .watch:
            return try PublicMediaAdapter.project(kind, id: id, item: item)
        case .ipa, .word, .stress, .endings, .linking:
            guard let pronunciation else { throw PublicCurriculumError.unsupported }
            return .pronunciation(try PublicPronunciation(kind, id: id, item: item, bundled: pronunciation))
        }
    }
}
