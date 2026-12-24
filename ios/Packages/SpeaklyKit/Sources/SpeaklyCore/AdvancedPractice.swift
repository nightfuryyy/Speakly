import Foundation

/// Public text only, with film attribution for excerpts. No network or recording data.
public struct AdvancedPack: Decodable, Sendable {
    public struct Label: Decodable, Sendable {
        public let vi, en: String
        public func text(_ english: Bool) -> String { english ? en : vi }
    }
    public struct Attribution: Decodable, Sendable {
        public let title, credit, license, source, licenseUrl: String
    }
    public struct Clip: Decodable, Sendable {
        public let text, phrase: String
        public let meaning: Label
        public let attribution: Attribution?
    }
    public struct Question: Decodable, Sendable {
        public let prompt: Label
        public let choices: [Label]
        public let answer: Int
        public let evidence: String
    }
    public struct Gist: Decodable, Sendable {
        public let lines: [String]
        public let questions: [Question]
    }
    public struct Round: Decodable, Sendable {
        public let words: [String]
        public let before, after: String
    }
    public struct Contrast: Decodable, Sendable {
        public let phones: [String]
        public let rounds: [Round]
    }
    public struct EchoStep: Decodable, Sendable {
        public enum Mode: String, Decodable, Sendable { case echo, shadow, solo }
        public let mode: Mode
        public let text: String
        public let stress, pause: String?
    }
    public struct Echo: Decodable, Sendable {
        public let title: [String]
        public let steps: [EchoStep]
    }
    public struct Story: Decodable, Sendable {
        public let title: [String]
        public let prompt: String
        public let points: [String]
    }
    public struct Choice: Decodable, Sendable {
        public let line, reply: String
        public let advances: Bool
    }
    public struct Role: Decodable, Sendable {
        public let brief: [String]
        public let opening: String
        public let choices: [[Choice]]
    }
    public struct Scene: Decodable, Sendable {
        public let title: [String]
        public let rounds: [Role]
    }

    public let sha: String
    public let clips: [Clip]
    public let gist: [Gist]
    public let contrasts: [Contrast]
    public let echo: [Echo]
    public let storyPairs: [[Story]]
    public let gap: [Scene]

    public static let bundled: AdvancedPack? = try? decode(Data(AdvancedSnapshot.json.utf8))

    static func decode(_ data: Data) throws -> Self {
        let pack = try JSONDecoder().decode(Self.self, from: data)
        guard pack.sha == "afe790a66aa61b02d1a8b12a451ece6d38711f66",
              pack.clips.count == 8, pack.gist.count == 3, pack.contrasts.count == 27,
              pack.echo.count == 5, pack.storyPairs.count == 4, pack.gap.count == 3
        else { throw PracticeError.content }

        for clip in pack.clips {
            guard !clip.phrase.isEmpty, clip.text.localizedCaseInsensitiveContains(clip.phrase)
            else { throw PracticeError.content }
            if let a = clip.attribution {
                guard a.source.hasPrefix("https://"), a.licenseUrl.hasPrefix("https://creativecommons.org/")
                else { throw PracticeError.content }
            }
        }
        for story in pack.gist {
            guard !story.lines.isEmpty, story.questions.count == 2 else { throw PracticeError.content }
            for question in story.questions {
                guard question.choices.count == 3, question.choices.indices.contains(question.answer),
                      story.lines.joined(separator: " ").contains(question.evidence)
                else { throw PracticeError.content }
            }
        }
        for pair in pack.contrasts {
            guard pair.phones.count == 2, (2...3).contains(pair.rounds.count),
                  pair.rounds.allSatisfy({ $0.words.count == 2 && $0.words[0] != $0.words[1] })
            else { throw PracticeError.content }
        }
        for unit in pack.echo {
            guard unit.title.count == 2, unit.steps.count >= 3, unit.steps.last?.mode == .solo,
                  unit.steps.dropLast().last?.mode == .shadow,
                  unit.steps.dropLast(2).allSatisfy({ $0.mode == .echo })
            else { throw PracticeError.content }
        }
        for pair in pack.storyPairs {
            guard pair.count == 2, pair.allSatisfy({ $0.title.count == 2 && $0.points.count == 3 })
            else { throw PracticeError.content }
        }
        for scene in pack.gap {
            guard scene.title.count == 2, scene.rounds.count == 2 else { throw PracticeError.content }
            for role in scene.rounds {
                guard role.brief.count == 2, role.choices.count == 3 else { throw PracticeError.content }
                for options in role.choices {
                    guard options.count == 3, options.filter(\.advances).count == 1
                    else { throw PracticeError.content }
                }
            }
        }
        return pack
    }
}

/// Micro-dictation accepts these spoken equivalents only when they improve the alignment.
public struct AdvancedAlignment: Sendable {
    public struct Gap: Equatable, Sendable {
        public let expected, actual: String
    }
    public let matches, total, extra: Int
    public let gaps: [Gap]

    public init(clip: AdvancedPack.Clip, typed: String) throws {
        guard typed.utf16.count <= 400 else { throw PracticeError.content }
        var result = try MediaDictation.check([clip.text], answer: typed)
        let rules: [(String, String)] = [
            (#"\bisn['’]?t\b"#, "is not"), (#"\bit is\b"#, "it's"), (#"\bi am\b"#, "I'm"),
            (#"\bdo not\b"#, "don't"), (#"\bdoes not\b"#, "doesn't"),
            (#"\bgate keepers\b"#, "gatekeepers"), (#"\b(?:um+|uh+)\W+(?=i['’]?m searching\b)"#, ""),
        ]
        let alternative = rules.reduce(typed) { text, rule in
            text.replacingOccurrences(of: rule.0, with: rule.1, options: [.regularExpression, .caseInsensitive])
        }
        if alternative != typed {
            let other = try MediaDictation.check([clip.text], answer: alternative)
            if other.score > result.score { result = other }
        }
        matches = result.edits.filter { $0.kind == .correct }.count
        total = result.edits.filter { $0.expected != nil }.count
        extra = result.edits.filter { $0.kind == .extra }.count
        gaps = result.edits.split { $0.kind == .correct }.map { run in
            Gap(expected: run.compactMap(\.expected).joined(separator: " "),
                actual: run.compactMap(\.actual).joined(separator: " "))
        }
    }
}

public struct AdvancedGistRun: Sendable {
    public private(set) var answers = [Int]()
    public private(set) var heard = false
    public private(set) var assisted = false
    public var complete: Bool { answers.count == 2 }

    public init() {}
    public mutating func didHear() { heard = true }
    public mutating func showTranscript() {
        if heard && !complete { assisted = true }
    }
    public mutating func select(_ answer: Int) {
        guard !complete, heard, (0..<3).contains(answer) else { return }
        answers.append(answer)
        heard = false
    }
}

/// The learner picks a speech act; the recording is never interpreted or uploaded.
public struct AdvancedConversation: Sendable {
    public let scene: AdvancedPack.Scene
    public private(set) var role = 0
    public private(set) var path = [AdvancedPack.Choice]()
    public private(set) var retry: AdvancedPack.Choice?
    public init(_ scene: AdvancedPack.Scene) { self.scene = scene }
    public var current: AdvancedPack.Role { scene.rounds[role] }
    public var done: Bool { path.count == current.choices.count }
    public var options: [AdvancedPack.Choice] { done ? [] : current.choices[path.count] }
    public var partner: String { retry?.reply ?? path.last?.reply ?? current.opening }

    public mutating func select(_ index: Int, step: Int) {
        guard step == path.count, options.indices.contains(index) else { return }
        let pick = options[index]
        if pick.advances {
            path.append(pick)
            retry = nil
        } else {
            retry = pick
        }
    }

    public mutating func swap() {
        guard done, role == 0 else { return }
        role = 1
        path.removeAll()
        retry = nil
    }
}

public struct AdvancedRetell: Sendable {
    public struct Result: Sendable {
        public let seconds: Int
        public var checked = Set<Int>()
    }
    public let gentle: Bool
    public private(set) var index = 0
    public private(set) var results = [Result]()
    private static let standard: [RecordingWindow] = [.retellFour, .retellThree, .retellTwo, .retellTwo]
    private static let shorter: [RecordingWindow] = [.retellGentle, .retellGentle, .retellGentle]
    private var windows: [RecordingWindow] { gentle ? Self.shorter : Self.standard }
    public var recordingWindow: RecordingWindow { windows[index] }
    public var limits: [Int] { windows.map(\.rawValue) }
    public var seconds: Int { recordingWindow.rawValue }
    public var transfer: Bool { index == windows.count - 1 }
    public var finished: Bool { results.count > index }
    public init(gentle: Bool = false) { self.gentle = gentle }

    public mutating func finish(elapsed: Int) {
        guard !finished, elapsed > 0 else { return }
        results.append(Result(seconds: min(elapsed, seconds)))
    }
    public mutating func toggle(_ point: Int) {
        guard finished, (0..<3).contains(point) else { return }
        if !results[index].checked.insert(point).inserted { results[index].checked.remove(point) }
    }
    public mutating func advance() {
        guard finished, !transfer else { return }
        index += 1
    }
}

/// Optional voice played during an already active recording. Never open a second microphone.
@MainActor public protocol AdvancedShadow: AnyObject {
    func prepare(_ text: String) async
    func start(_ text: String) -> Bool
    func stop()
}
