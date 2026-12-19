import Foundation

public enum InterviewError: Error, Equatable, Sendable {
    case invalidQuestions, invalidReview, noAnswer, noFollowUp, complete, unavailable
}

public enum InterviewLevel: String, Codable, CaseIterable, Sendable {
    case entry = "Mới đi làm"
    case experienced = "Có kinh nghiệm"
    case manager = "Quản lý"

    public func title(_ english: Bool) -> String {
        guard english else { return rawValue }
        switch self {
        case .entry: return "Entry level"
        case .experienced: return "Experienced"
        case .manager: return "Manager"
        }
    }
}

public struct InterviewProfile: Codable, Equatable, Sendable {
    public var trackId = "general"
    public var level = InterviewLevel.entry
    public var size = 3
    public var currentJob = ""
    public var title = ""
    public var preferences = ""
    public var job = ""
    public var remember = false

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        trackId = try c.decodeIfPresent(String.self, forKey: .trackId) ?? "general"
        level = try c.decodeIfPresent(InterviewLevel.self, forKey: .level) ?? .entry
        size = try c.decodeIfPresent(Int.self, forKey: .size) ?? 3
        currentJob = try c.decodeIfPresent(String.self, forKey: .currentJob) ?? ""
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        preferences = try c.decodeIfPresent(String.self, forKey: .preferences) ?? ""
        job = try c.decodeIfPresent(String.self, forKey: .job) ?? ""
        remember = try c.decodeIfPresent(Bool.self, forKey: .remember) ?? false
        self = bounded
    }

    public var bounded: Self {
        var value = self
        value.trackId = InterviewTrack.validSlug(trackId) ? trackId : "general"
        value.size = size == 6 ? 6 : 3
        value.currentJob = Self.clip(currentJob, 240)
        value.title = Self.clip(title, 90)
        value.preferences = Self.clip(preferences, 800)
        value.job = Self.clip(job, 1_600)
        return value
    }

    public static func clip(_ input: String, _ limit: Int) -> String {
        var remaining = limit
        var output = ""
        for unit in input {
            remaining -= String(unit).utf16.count
            if remaining < 0 { break }
            output.append(unit)
        }
        return output
    }
}

public struct InterviewPrompt: Codable, Sendable, Equatable {
    public let en: String
    public let vi: String
    public let tip: String
    public let tipEN: String?
    public let example: String?

    public func card(id: String) -> LearningCard {
        LearningCard(id: "interview:" + id, text: en, vi: vi, ipa: nil,
                     tip: LearningLabel(vi: tip, en: tipEN ?? tip), level: "B1–C1",
                     phrase: nil, meaning: nil, gap: nil, starter: nil, answer: example, recall: nil, goal: nil)
    }

    static func visible(_ text: String, limit: Int) -> String {
        let value = InterviewProfile.clip(text.trimmingCharacters(in: .whitespacesAndNewlines), limit)
        let visible = value.unicodeScalars.contains {
            !$0.properties.isWhitespace && $0.properties.generalCategory != .format &&
            $0.properties.generalCategory != .control
        }
        return visible ? value : ""
    }

    // Match the generated-question contract in src/coach.js. Never treat a
    // generated question as a bundled sample with a matching media path.
    public static func generated(_ data: Data, count: Int) throws -> [Self] {
        struct Raw: Decodable {
            struct Item: Decodable { let en: String; let vi: String; let tip: String }
            let questions: [Item]
        }
        guard [3, 6].contains(count), data.count <= 128 * 1_024,
              let content = try? JSONDecoder().decode(Raw.self, from: data),
              content.questions.count == count else { throw InterviewError.invalidQuestions }
        var seen = Set<String>()
        return try content.questions.map { item in
            let en = visible(item.en, limit: 350)
            let vi = visible(item.vi, limit: 450)
            let tip = visible(item.tip, limit: 600)
            guard !en.isEmpty, !vi.isEmpty, !tip.isEmpty, seen.insert(en.lowercased()).inserted
            else { throw InterviewError.invalidQuestions }
            return Self(en: en, vi: vi, tip: tip, tipEN: nil, example: nil)
        }
    }
}

public struct InterviewTrack: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let title: String
    public let titleEN: String?
    public let questions: [InterviewPrompt]

    public static func validSlug(_ slug: String) -> Bool {
        !slug.isEmpty && slug.utf8.count <= 120 &&
        slug.range(of: #"^[a-z0-9][a-z0-9_-]{0,119}\z"#, options: .regularExpression) != nil
    }

    public func name(_ english: Bool) -> String { english ? (titleEN ?? title) : title }

    public var isValid: Bool {
        func valid(_ string: String) -> Bool {
            string.utf16.count <= 4_096 && !InterviewPrompt.visible(string, limit: 4_096).isEmpty
        }
        return Self.validSlug(id) && valid(title) && (6...96).contains(questions.count) &&
            questions.allSatisfy { q in
                valid(q.en) && valid(q.vi) && valid(q.tip) && valid(q.example ?? "")
            }
    }

    // Render a fallback without mutating the saved preference. Snapshot the
    // chosen track at session start, not whenever public content refreshes.
    public static func select(_ preferred: String, in tracks: [Self]) throws -> Self {
        if let exact = tracks.first(where: { $0.id == preferred && $0.isValid }) { return exact }
        if let general = tracks.first(where: { $0.id == "general" && $0.isValid }) { return general }
        guard let first = bundled.first, first.isValid else { throw InterviewError.invalidQuestions }
        return first
    }
}

// Optional provider boundary. A caller must supply a configured client; the
// bundled app doesn't fabricate a review. No audio bytes nor provider secrets
// are part of an interview request. Draft answers stay local until approved.
public struct InterviewRequest: Sendable {
    public let profile: InterviewProfile
    public let track: String
    public let question: String
    public let answer: String
    public let previousQuestion: String?
    public let previousAnswer: String?
}

public protocol InterviewReviewer: Sendable {
    var provider: String { get }
    func assess(_ request: InterviewRequest) async throws -> Data
}

public struct InterviewReview: Sendable, Equatable {
    public let content: String
    public let usage: String
    public let suggestion: String
    public let followUp: InterviewPrompt?

    public static func decode(_ data: Data) throws -> Self {
        guard data.count <= 64 * 1_024,
              let dictionary = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw InterviewError.invalidReview }
        func read(_ name: String, _ max: Int = 2_000) -> String {
            InterviewPrompt.visible(dictionary[name] as? String ?? "", limit: max)
        }
        let content = read("content")
        let usage = read("usage")
        let suggestion = read("suggestion")
        guard !content.isEmpty || !usage.isEmpty || !suggestion.isEmpty else {
            throw InterviewError.invalidReview
        }
        let next = read("reply", 350)
        let translation = read("translation", 450)
        let tip = read("hint", 600)
        let followUp = next.isEmpty || translation.isEmpty ? nil :
            InterviewPrompt(en: next, vi: translation,
                            tip: tip.isEmpty ? "Nêu ví dụ và phần bạn phụ trách." : tip,
                            tipEN: tip.isEmpty ? "Give an example and explain your part." : nil,
                            example: nil)
        return Self(content: content, usage: usage, suggestion: suggestion, followUp: followUp)
    }
}

public struct InterviewEntry: Identifiable, Sendable {
    public let id: String
    public let question: InterviewPrompt
    public let answer: String
    public let recorded: Bool
    public let review: InterviewReview?
    public var answered: Bool { recorded || !answer.isEmpty }

    public func summary(_ english: Bool) -> String {
        let status = recorded ? (english ? "Recording made; transcript not kept in notes." : "Đã ghi âm; ghi chú không lưu bản chép lời.")
                              : (english ? "Skipped" : "Đã bỏ qua")
        let hint = english ? question.tipEN ?? question.tip : question.tip
        return [question.en, question.vi, answer.isEmpty ? status : answer,
                review?.content ?? "", review?.usage ?? "", review?.suggestion ?? "",
                (english ? "Practice tip: " : "Gợi ý luyện lại: ") + hint]
            .filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

public struct InterviewRun: Sendable, Identifiable {
    public let id = UUID()
    public let profile: InterviewProfile
    public let track: InterviewTrack
    public let questions: [InterviewPrompt]
    public let isGenerated: Bool
    public private(set) var index = 0
    public private(set) var followUp: InterviewPrompt?
    public private(set) var entries = [InterviewEntry]()

    public init(profile: InterviewProfile, tracks: [InterviewTrack] = InterviewTrack.bundled,
                generated: Data? = nil) throws {
        let config = profile.bounded
        let chosen = try InterviewTrack.select(config.trackId, in: tracks)
        self.profile = config
        self.track = chosen
        isGenerated = generated != nil
        if let generated {
            self.questions = try InterviewPrompt.generated(generated, count: config.size)
        } else {
            self.questions = Array(chosen.questions.prefix(config.size))
        }
    }

    public var question: InterviewPrompt? {
        if let followUp { return followUp }
        return questions.indices.contains(index) ? questions[index] : nil
    }

    public var questionID: String { "\(track.id):\(index)" + (followUp == nil ? "" : ":follow") }
    public var answered: Int { entries.filter(\.answered).count }
    public var reviewed: Int { entries.filter { $0.review != nil }.count }
    public var extraCount: Int { entries.filter { $0.id.hasSuffix(":follow") }.count }

    public func request(_ draft: String) throws -> InterviewRequest {
        guard let question else { throw InterviewError.complete }
        let reply = InterviewPrompt.visible(draft, limit: 4_096)
        guard !reply.isEmpty else { throw InterviewError.noAnswer }
        let prior = followUp == nil ? nil : entries.last
        var sanitized = profile
        sanitized.remember = false
        sanitized.trackId = track.id
        return InterviewRequest(profile: sanitized, track: track.title, question: question.en, answer: reply,
                                previousQuestion: prior?.question.en, previousAnswer: prior?.answer)
    }

    public mutating func advance(answer: String, recorded: Bool, review: InterviewReview? = nil,
                                 askFollowUp: Bool = false) throws {
        guard let question else { throw InterviewError.complete }
        let clean = InterviewPrompt.visible(answer, limit: 4_096)
        guard review == nil || !clean.isEmpty else { throw InterviewError.noAnswer }
        if askFollowUp && (followUp != nil || review?.followUp == nil) { throw InterviewError.noFollowUp }
        entries.append(InterviewEntry(id: questionID, question: question, answer: clean,
                                      recorded: recorded, review: review))
        if askFollowUp {
            followUp = review?.followUp
        } else {
            followUp = nil
            index += 1
        }
    }

    public func report(english: Bool) -> String {
        let heading = profile.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = heading.isEmpty ? track.name(english) : heading
        let body = entries.enumerated().map { "\($0.offset + 1). " + $0.element.summary(english) }
        return ([name] + body).joined(separator: "\n\n")
    }
}
