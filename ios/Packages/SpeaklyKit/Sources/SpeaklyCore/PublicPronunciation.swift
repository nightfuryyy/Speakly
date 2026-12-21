import Foundation

/// The wire omits native clip, voicing and highlighting metadata. Keep those
/// from the matching slot only when the spoken prompts and quiz still agree.
enum PublicPronunciation: Sendable {
    typealias Catalog = PronunciationCatalog
    typealias Object = CurriculumPage.Record
    case guide(String, Catalog.Guide)
    case word(Catalog.Trap)
    case drill(Catalog.Drill)

    init(_ kind: CurriculumKind, id: String, item: Object, bundled: Catalog) throws {
        let invalid = PublicCurriculumError.invalidPage
        func text(_ key: String) throws -> String { try CurriculumAdapter.text(item[key]) }
        func matches(_ key: String, _ value: String) -> Bool { item[key] as? String == value }
        func language(_ key: String) throws -> Object {
            guard let fields = item[key] as? Object else { throw invalid }
            return fields
        }
        let vi = try language("vi")
        let en = try language("en")
        switch kind {
        case .ipa:
            let sound = try text("sound")
            guard let base = bundled.guides[sound], base.id == id, matches("word", base.word),
                  matches("phrase", base.phrase), matches("sentence", base.sentence) else { throw invalid }
            self = try .guide(sound, Catalog.Guide(
                id: id, word: base.word, phrase: base.phrase, sentence: base.sentence,
                phraseVi: text("phraseVi"), sentenceVi: text("sentenceVi"), clip: base.clip,
                voiced: base.voiced, vi: Self.coaching(vi), en: Self.coaching(en)))
        case .word:
            guard let base = bundled.words.first(where: { $0.id == id }), matches("word", base.word),
                  matches("phrase", base.phrase), matches("sentence", base.sentence),
                  matches("group", base.group), matches("ipa", base.ipa),
                  item["syllables"] as? [String] == base.syllables,
                  CurriculumPage.number(item["stress"], to: base.syllables.count - 1) == base.stress,
                  let reading = vi["reading"] as? Object else { throw invalid }
            let cue = try Catalog.Cue(wrong: CurriculumAdapter.text(reading["wrong"]),
                                      closer: CurriculumAdapter.text(reading["closer"]))
            self = try .word(Catalog.Trap(
                id: id, word: base.word, group: base.group, phrase: base.phrase, sentence: base.sentence,
                ipa: base.ipa, source: base.source, syllables: base.syllables, stress: base.stress,
                workplace: base.workplace, vi: Self.explanation(vi, cue: cue), en: Self.explanation(en),
                clips: base.clips, evidence: base.evidence))
        case .stress, .endings, .linking:
            guard let slug = item["id"] as? String, id == kind.rawValue + ":" + slug,
                  let base = bundled.drills.first(where: { $0.id == slug && $0.mode == kind.rawValue }),
                  matches("phrase", base.phrase), matches("level", base.level),
                  CurriculumPage.number(item["answer"], to: 96) == base.answer else { throw invalid }
            if kind == .linking {
                guard item["tokens"] as? [String] == base.tokens,
                      let other = CurriculumPage.number(item["distractor"], to: base.tokens.count - 2),
                      other != base.answer, Set(base.options.map(\.value)) == Set([base.answer, other]),
                      base.join == base.answer + 1 else { throw invalid }
                _ = try text("sound")
                _ = try text("kind")
            } else {
                let stress = kind == .stress
                guard let word = base.word, let ipa = base.ipa, matches("word", word), matches("ipa", ipa),
                      let choices = item[stress ? "syllables" : "choices"] as? [String],
                      choices.count == base.options.count else { throw invalid }
                for (index, choice) in choices.enumerated() {
                    let label = (stress ? "\(index + 1). " : "") + "/\(choice)/"
                    guard base.options[index].value == index, base.options[index].en == label else { throw invalid }
                }
            }
            self = try .drill(Catalog.Drill(
                id: slug, mode: base.mode, level: base.level, phrase: base.phrase,
                word: base.word, ipa: base.ipa, feature: base.feature, focusText: base.focusText,
                focusClip: base.focusClip, clip: base.clip, source: base.source,
                vi: Self.prompt(vi, meaning: true, drill: kind == .linking),
                en: Self.prompt(en, meaning: false, drill: kind == .linking),
                tokens: base.tokens, hints: base.hints, marked: base.marked, join: base.join,
                answer: base.answer, options: base.options))
        default: throw invalid
        }
    }

    private static func coaching(_ fields: Object) throws -> Catalog.Coaching {
        func field(_ key: String) throws -> String { try CurriculumAdapter.text(fields[key]) }
        return try .init(name: field("name"), mouth: field("mouth"), tongue: field("tongue"),
                         air: field("air"), cue: field("cue"), mistake: field("mistake"),
                         check: field("check"), bridge: field("bridge"))
    }

    private static func explanation(_ fields: Object, cue: Catalog.Cue? = nil) throws -> Catalog.Explanation {
        func field(_ key: String) throws -> String { try CurriculumAdapter.text(fields[key]) }
        return try .init(meaning: field("meaning"), trap: field("trap"), fix: field("fix"), check: field("check"),
                         phrase: cue == nil ? nil : field("phrase"), sentence: cue == nil ? nil : field("sentence"),
                         note: fields["note"] == nil ? nil : field("note"), reading: cue)
    }

    private static func prompt(_ fields: Object, meaning: Bool, drill: Bool) throws -> Catalog.Drill.PromptInfo {
        func field(_ key: String) throws -> String { try CurriculumAdapter.text(fields[key]) }
        return try .init(meaning: meaning ? field("meaning") : nil, drill: drill ? field("drill") : nil,
                         focus: field("focus"), explanation: field("explanation"))
    }
}
