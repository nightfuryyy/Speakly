import Foundation

public enum StudioGuide {
    public enum Page: String, Sendable, CaseIterable {
        case today, speaking, library, review, progress, advanced, studio, pronunciation, settings
        public func label(english: Bool) -> String {
            switch self {
            case .today: english ? "Today" : "Hôm nay"
            case .speaking: english ? "Speaking" : "Luyện nói"
            case .library: english ? "Library" : "Kho bài"
            case .review: english ? "Review" : "Ôn tập"
            case .progress: english ? "Progress" : "Tiến độ"
            case .advanced: english ? "Advanced" : "Nâng cao"
            case .studio: english ? "Create an AI exercise" : "Tạo bài luyện với AI"
            case .pronunciation: english ? "Pronunciation" : "Phát âm"
            case .settings: english ? "AI settings" : "Cài đặt AI"
            }
        }
    }

    /// Intentionally has no learner text, identifiers, microphone data, or profile.
    public struct Context: Sendable {
        public enum Step: String, Sendable { case listening, recording, reviewing, ready }
        public let page: Page
        public let step: Step?

        public init(page: Page, step: Step? = nil) {
            self.page = page
            self.step = step
        }
    }

    public enum LocalReply: Sendable, Equatable {
        case instruction(String), draft(StudioDraft), external
    }

    public struct Answer: Sendable, Equatable {
        public let text: String
        public let ipa: String?
    }

    public static func local(_ raw: String, english: Bool, context: Context? = nil) throws -> LocalReply {
        let question = try clean(raw)
        let q = normalize(question)
        func label(_ vi: String, _ en: String) -> LocalReply { .instruction(english ? en : vi) }
        if dictionary(q) { return .external }
        if let draft = draft(question, canonical: q) { return .draft(draft) }
        if needsContext(q), let context {
            let location = context.page.label(english: english)
            switch context.step {
            case .recording:
                return label("Bạn đang ở \(location). Hãy dừng ghi âm và nghe lại trước khi chuyển bài.",
                             "You are in \(location). Stop recording and listen back before changing exercises.")
            case .listening:
                return label("Bạn đang ở \(location). Nghe mẫu một lần, sau đó thử nhắc lại mà không nhìn chữ.",
                             "You are in \(location). Listen to the sample once, then try repeating it without reading.")
            case .reviewing:
                return label("Bạn đang ở \(location). Ôn một câu đến hạn hoặc một thẻ khó trước.",
                             "You are in \(location). Review one due sentence or one difficult card first.")
            default:
                return label("Bạn đang ở \(location). Nếu chưa biết bắt đầu ở đâu, chọn một bài ngắn trong mục Hôm nay.",
                             "You are in \(location). If you are unsure where to start, try one short exercise in Today.")
            }
        }
        if matches(q, #"\b(phuong phap|cai thien|luyen .* hieu qua|hoc .* hieu qua|how to learn|how .* improve|study (?:method|tips)|practice .* effectively)\b"#) {
            if matches(q, #"\b(nghe|listen(?:ing)?)\b"#) {
                return label("Chọn đoạn có lời 10–20 giây. Nghe lần đầu để đoán ý, lần hai để chép một câu, rồi đối chiếu và nghe lại đúng chỗ bạn bỏ sót.",
                             "Choose 10–20 seconds of speech. First listen for the idea, then transcribe one sentence, compare it, and replay only what you missed.")
            }
            return label("Chọn một tình huống quen. Nói 30 giây, nghe lại và chọn đúng một điểm để sửa. Làm lại mà không nhìn mẫu. Ví dụ: giải thích vì sao bạn cần đổi ca.",
                         "Pick a familiar situation. Speak for 30 seconds, listen back, fix one thing, then try again without the model. For example, explain why you need to swap a shift.")
        }
        if matches(q, #"\b(luu (?:lai )?cau|cau da luu|save (?:a |the |this )?sentence|saved sentences?)\b"#) {
            return label("Trong Luyện nói, mở câu cần giữ và bấm nút lưu cạnh câu. Vào Ôn tập để mở lại câu đã lưu.",
                         "In Speaking, open the sentence and use its save control. Go to Review to find it again.")
        }
        if matches(q, #"\b(sao luu|khoi phuc|backup|restore)\b"#) {
            return label("Mở Ôn tập → Sao lưu và khôi phục. Chọn tệp JSON trong Tệp, xem nhóm dữ liệu rồi xác nhận. Chọn đúng dạng sao lưu hoặc thẻ ôn.",
                         "Open Review → Backup and restore. Choose a JSON file in Files, review the data groups, and confirm. Choose the matching backup or flashcard format.")
        }
        if matches(q, #"\b(cach|lam sao|o dau|how|where|show me)\b"#) &&
            matches(q, #"\b(tao bai|soan bai|studio|generate an? exercise|create .* exercise)\b"#) {
            return label("Mở Tạo bài luyện với AI, chọn dạng bài, trình độ và chủ đề. Kiểm tra yêu cầu rồi bấm Tạo bài. Trợ lý cũng có thể soạn bản nháp.",
                         "Open Create an AI exercise, choose the type, level, and topic, then review the request and select Generate. The assistant can also prepare a draft.")
        }
        if matches(q, #"\b(ghi am|thu am|nghe lai|micro|record(?:ing)?|listen back|microphone)\b"#)
            && matches(q, #"\b(cach|lam sao|o dau|how|where|khong (?:nghe|ghi)|not (?:recording|working))\b"#) {
            return label("Trong bài nói, nghe câu mẫu trước. Bấm Ghi âm, dừng khi nói xong và chọn Nghe lại. Nếu không ghi được, kiểm tra quyền Micro của Speakly trong Cài đặt iOS.",
                         "In a speaking exercise, listen to the sample. Select Record, stop after you speak, then listen back. If recording fails, check Speakly’s Microphone permission in iOS Settings.")
        }
        if matches(q, #"\b(han muc|quota|429)\b"#) {
            return label("429 nghĩa là dịch vụ đã giới hạn yêu cầu. Đợi theo thời gian hiển thị trong lỗi rồi thử lại. Trong lúc chờ vẫn có thể mở bài đã lưu hoặc kho bài có sẵn.",
                         "429 means the provider is rate-limiting requests. Wait as indicated by the error before trying again. You can still use saved exercises or the built-in library.")
        }
        if matches(q, #"\b(on the|flashcards?|the on)\b"#) {
            return label("Vào Ôn tập để mở thẻ, thử nhớ đáp án trước khi lật thẻ rồi chọn mức độ. Tệp thẻ ôn nhập theo cách gộp, không ghi đè lịch cũ.",
                         "Open Review to study your cards. Try to recall each answer before flipping it, then choose a grade. Flashcard imports merge without overwriting your schedule.")
        }
        return .external
    }

    public static func prompt(for raw: String, english: Bool, context: Context? = nil) throws -> StudioTextPrompt {
        let question = try clean(raw)
        let q = normalize(question)
        var system = """
        You are the Speakly iOS English-learning assistant. Answer the question directly in \(english ? "English" : "Vietnamese").
        For a learning-method question, suggest one practical activity, one short English example, and a way to check it.
        For translations/definitions of an English word or short phrase, include its General American IPA as one slash-delimited transcription. For translations of whole sentences, no IPA is needed.
        Do not claim to have listened, measured the speaker, changed settings, created an exercise, or taken an action.
        Never add a current-screen or progress preamble unless the question explicitly asks for current context and trusted page metadata is supplied here.
        No links, credentials, citations, personal details, copyrighted excerpts, HTML, or Markdown.
        Return one JSON object, with exact fields "answer" (string, max 1600 characters), and "ipa" (string or null). Leave "ipa" null for other requests.
        """
        if needsContext(q), let context {
            // Fixed enums only; do not interpolate a lesson title or private learning state.
            system += "\nCurrent page: \(context.page.rawValue). Local action stage: \(context.step?.rawValue ?? "unknown")."
        }
        let request = try JSONSerialization.data(withJSONObject: ["question": question], options: [.sortedKeys])
        return StudioTextPrompt(system: system, user: String(decoding: request, as: UTF8.self))
    }

    public static func interpret(_ raw: String, question: String) throws -> Answer {
        guard raw.utf16.count <= 4500 else { throw StudioIssue.tooLarge }
        guard let data = (try? JSONSerialization.jsonObject(with: Data(raw.utf8))) as? [String: Any],
              let response = data["answer"] as? String, response.utf16.count <= 1600 else {
            throw StudioIssue.invalidExercise
        }
        let q = normalize(question)
        let cleaned = try StudioPrivacy.line(response, limit: 1600)
        let staticAnswer = !needsContext(q) ? cleaned.replacingOccurrences(
            of: #"(?i)(^|[.!?]\s+)(?:(?:currently|right now|hiện tại|bây giờ)[,:]?\s+)?(?:bạn đang (?:ở|học|luyện)|you(?: are|['’]re) (?:currently )?(?:on |in |viewing |studying |practic(?:ing|sing) ))[^.!?]*(?:[.!?]\s*|$)"#,
            with: "$1", options: .regularExpression
        ).trimmingCharacters(in: .whitespacesAndNewlines) : cleaned
        guard !staticAnswer.isEmpty else { throw StudioIssue.invalidExercise }
        var ipa: String?
        if dictionary(q) {
            if let value = data["ipa"] as? String, value.utf16.count <= 100,
               value.range(of: #"^/[\p{L}\p{M}ˈˌ.ː \-]+/$"#, options: .regularExpression) != nil,
               !StudioPrivacy.containsSecretOrContact(value) {
                ipa = value
            } else if !matches(q, #"\b(dich (?:cau|doan)|translate (?:this |the )?(?:sentence|paragraph))\b"#) {
                // Never invent an IPA transcription if the provider omitted it or returned invalid markup.
                ipa = nil
            }
        }
        return Answer(text: staticAnswer, ipa: ipa)
    }

    public static func expectsIPA(for raw: String) -> Bool {
        let q = normalize(raw)
        return dictionary(q) && !matches(q, #"\b(dich (?:cau|doan)|translate (?:this |the )?(?:sentence|paragraph))\b"#)
    }

    private static func clean(_ raw: String) throws -> String {
        do { return try StudioPrivacy.line(raw, limit: 500) }
        catch StudioIssue.sensitiveText { throw StudioIssue.sensitiveText }
        catch { throw StudioIssue.badTopic }
    }

    private static func normalize(_ raw: String) -> String {
        raw.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: #"[^a-z0-9]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    private static func matches(_ text: String, _ regex: String) -> Bool {
        text.range(of: regex, options: .regularExpression) != nil
    }

    private static func dictionary(_ q: String) -> Bool {
        matches(q, #"\b(dich|giai nghia|nghia la gi|translate|define|what (?:is|does) .+ mean)\b"#)
    }

    private static func needsContext(_ q: String) -> Bool {
        !dictionary(q) && matches(q, #"\b(hoc gi tiep|bay gio hoc gi|tiep theo|buoc tiep theo|bam (?:vao )?dau|dang o dau|man hinh (?:nay|hien tai)|bai (?:nay|dang hoc)|tien do cua (?:toi|minh)|current (?:page|screen|lesson|step|progress)|this (?:screen|page|lesson)|where (?:am i|should i click)|my progress|what should i (?:study|do) next|next step)\b"#)
    }

    private static func draft(_ original: String, canonical: String) -> StudioDraft? {
        let start = #"^(?:(?:hay|xin|vui long|ban co the|toi muon|minh muon|giup toi|please|can you|could you|would you|i want to) )*(?:tao|soan|thiet ke|viet|create|make|generate|write|design)\b"#
        guard matches(canonical, start),
              !matches(canonical, #"\b(o dau|bang cach nao|the nao|where|how)$"#) else { return nil }
        let themes: [(StudioMode, String)] = [
            (.dictation, #"\b(nghe chep|chep chinh ta|dictation)\b"#),
            (.song, #"\b(bai hat|loi hat|song|lyrics)\b"#),
            (.topic, #"\b(thanh ngu|con vat|dong vat|danh sach|nghe noi|animals?|idioms?|topic listening|list of)\b"#),
            (.pronunciation, #"\b(phat am|pronunciation)\b"#),
            (.reading, #"\b(doc hieu|bai doc|reading|passage)\b"#),
            (.grammar, #"\b(ngu phap|grammar)\b"#),
            (.writing, #"\b(luyen viet|bai viet|writing)\b"#),
            (.vocabulary, #"\b(tu vung|vocabulary|flashcards?)\b"#),
            (.quiz, #"\b(trac nghiem|quiz|multiple choice)\b"#),
            (.speaking, #"\b(hoi thoai|phong van|luyen noi|bai hoc|bai luyen|bai tap|lesson|exercise|conversation|dialogue|interview|speaking)\b"#),
        ]
        guard let mode = themes.first(where: { matches(canonical, $0.1) })?.0 else { return nil }
        let level = canonical.range(of: #"\b[abc][12]\b"#, options: .regularExpression)
            .flatMap { StudioLevel(rawValue: canonical[$0].uppercased()) } ?? .b1
        let count = canonical.range(of: #"\b[0-9]+ (?=muc|tu\b|cum tu|loai|thanh ngu|idioms?|terms?|animals?|items?|entries|words?)"#,
                                    options: .regularExpression).flatMap {
            Int(canonical[$0].trimmingCharacters(in: .whitespaces)) ?? Int.max
        } ?? 10
        return StudioDraft(mode: mode, level: level, topic: original, count: count)
    }
}
