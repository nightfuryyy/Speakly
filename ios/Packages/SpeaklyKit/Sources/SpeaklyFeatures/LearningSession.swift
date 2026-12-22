#if os(iOS)
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

struct LearningSession: View {
    let shelf: LearningShelf
    let deck: LearningDeck
    let english: Bool
    let isSaved: (LearningCard) -> Bool
    var online: Bool? = nil
    let bookmark: (LearningCard) -> Void
    @State private var finished = false
    /// This session's own step. Another sheet or tab may move the same deck's saved progress.
    @State private var cursor: Int?
    @State private var turnCount: Int?
    // Session-only: never write personal replies, audio or transcripts to progress/backup.
    @State private var answers: [String: String] = [:]
    @State private var spoken = Set<String>()

    private var current: Int { min(cursor ?? shelf.progress.index(deck), total - 1) }
    private var total: Int { turnCount ?? shelf.progress.count(deck) }
    private func text(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                LearningStorageNotice(shelf: shelf, english: english)
                if finished {
                    done.speaklyStudyCard()
                } else {
                    header
                    if deck.kind == .reply || deck.kind == .roleplay { history }
                    if deck.kind == .routine && current == 3 {
                        schedule.speaklyStudyCard()
                    } else {
                        let card = deck.cards[current]
                        LearningExercise(shelf: shelf, deck: deck, index: current, total: total, english: english,
                                         saved: isSaved(card), bookmark: { bookmark(card) },
                                         previous: { move(-1) }, advance: { move(1) }, setTurns: setTurns,
                                         priorDraft: answers[card.id] ?? "", onReply: { draft, recorded in
                                             guard deck.kind == .reply || deck.kind == .roleplay else { return }
                                             answers[card.id] = draft
                                             if recorded { spoken.insert(card.id) }
                                         })
                            .id(card.id)
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 580, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .id(finished ? "complete" : deck.cards[current].id)
        // When the keyboard, a sheet or a different tab changes the retained scroll offset,
        // the learner can still see which step resumed without scrolling back to the top.
        .safeAreaInset(edge: .top, spacing: 0) {
            if !finished {
                HStack {
                    Text(text("Bước \(current + 1)/\(total)", "Step \(current + 1) of \(total)"))
                        .speaklyStep().layoutPriority(1)
                        .accessibilityIdentifier("library.counter")
                    ProgressView(value: Double(current + 1), total: Double(total)).accessibilityHidden(true)
                }
                .padding(.horizontal, 20).padding(.vertical, 6)
                .background(SpeaklyWeb.canvas)
                .overlay(alignment: .bottom) { Divider() }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .speaklyStudyPage()
        .navigationTitle(deck.title.title(english: english))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            guard cursor == nil else { return }
            let position = current
            cursor = position
            turnCount = total
            shelf.change { $0.select(position, in: deck) }
        }
    }

    @ViewBuilder private var history: some View {
        if current > 0 {
            DisclosureGroup(text("Các lượt trước", "Previous turns")) {
                ForEach(Array(deck.cards.prefix(current))) { card in
                    VStack(alignment: .leading) {
                        Text(card.text).font(.headline)
                        if let draft = answers[card.id], !draft.isEmpty { Text(draft) }
                        else if spoken.contains(card.id) {
                            Text(text("Đã trả lời bằng giọng nói; không lưu bản thu.", "Answered aloud; recording not retained."))
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
            }.accessibilityIdentifier("library.reply.history")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let online { PublicLessonSourceLabel(online: online, english: english) }
            if let label = deck.levelLabel {
                Text(label).font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
            }
            if deck.isDraft && deck.kind == .reading && current == 0 {
                Text(text("Đọc cả đoạn", "Read the full passage")).font(.callout)
            }
            if deck.kind == .roleplay && !deck.isDraft {
                Text(text("Hội thoại có sẵn. Trả lời theo cách của bạn rồi so sánh với gợi ý.",
                          "Scripted conversation. Give your own answer, then compare with an example."))
                    .font(.callout)
            }
        }
    }

    private func move(_ distance: Int) {
        let next = current + distance
        if next == total && deck.kind != .routine {
            shelf.change { $0.finish(deck) }
            finished = true
        } else if (0..<total).contains(next) {
            cursor = next
            shelf.change { $0.select(next, in: deck) }
        }
    }

    private func setTurns(_ count: Int) {
        shelf.change { $0.setTurns(count, in: deck) }
        turnCount = shelf.progress.count(deck)
        cursor = 0
    }

    private func review(tomorrow: Bool) {
        // Opening this session cleared the completion, so another one has scheduled the deck since.
        guard !shelf.progress.completed.contains(deck.id) else { finished = true; return }
        let step = current
        shelf.change {
            $0.select(step, in: deck)  // Scheduling only applies to the step saved in progress.
            $0.schedule(deck, tomorrow: tomorrow)
        }
        finished = shelf.progress.completed.contains(deck.id)
    }

    private var schedule: some View {
        let days = shelf.progress.recommendedDays(deck)
        return VStack(alignment: .leading, spacing: 12) {
            SpeaklyDisplay(text("Khi nào bạn muốn ôn lại?", "When would you like to review?"), style: .title2)
            Text(deck.cards[3].text)
            Text(text("Lịch này chỉ sắp bài đến hạn lên đầu danh sách. Không tự bật thông báo.",
                      "Due lessons appear first. Scheduling here does not turn on notifications."))
                .font(.callout)
            Button(days == 1 ? text("Ôn ngày mai", "Review tomorrow")
                             : text("Ôn sau \(days) ngày", "Review in \(days) days")) {
                review(tomorrow: false)
            }
            .buttonStyle(SpeaklyPrimaryButtonStyle()).controlSize(.large)
            .accessibilityIdentifier("library.schedule")
            if days > 1 {
                Button(text("Tôi muốn ôn ngày mai", "I'd prefer tomorrow")) { review(tomorrow: true) }
                    .buttonStyle(SpeaklySecondaryButtonStyle()).controlSize(.large)
            }
            Button(text("Quay lại", "Back")) { move(-1) }.buttonStyle(SpeaklyLinkButtonStyle())
        }
    }

    private var done: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(text("Bạn đã hoàn thành bài này", "Lesson complete"), systemImage: "checkmark.circle.fill")
                .font(SpeaklyWeb.readingFont).foregroundStyle(SpeaklyWeb.emerald)
                .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("library.completed")
            if let date = shelf.progress.reviewDates[deck.id] {
                Text(text("Lần ôn tiếp theo: ", "Next review: ") + date)
            }
            Button(text("Luyện lại", "Practice again")) {
                cursor = 0
                shelf.change { $0.select(0, in: deck) }
                finished = false
            }
            .buttonStyle(SpeaklyPrimaryButtonStyle()).controlSize(.large)
        }
    }
}

private struct LearningExercise: View {
    let shelf: LearningShelf
    let deck: LearningDeck
    let index: Int
    let total: Int
    let english: Bool
    let saved: Bool
    let bookmark: () -> Void
    let previous: () -> Void
    let advance: () -> Void
    let setTurns: (Int) -> Void
    let priorDraft: String
    let onReply: (String, Bool) -> Void
    @State private var player: PracticeModel?
    @State private var wholePassage: LearningDeck?
    @State private var selectedTarget = 0
    @State private var revealed = false
    @State private var matched = false
    @State private var wrong = false
    @State private var draft = ""
    @Environment(\.studyTools) private var studyTools
    @Environment(StudyExitGuard.self) private var exit: StudyExitGuard?
    @State private var hintsSeen = 0
    @FocusState private var editing: Bool
    @Environment(\.scenePhase) private var scenePhase

    private var card: LearningCard { deck.cards[index] }
    private var idle: Bool { player?.mode == .idle }
    private var isDue: Bool {
        deck.kind == .routine && index == 0 && shelf.progress.due(deck, today: LearningProgress.day(Date()))
    }
    private var hasReply: Bool {
        !matched && draft != priorDraft && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    /// A repeated line is throwaway practice; a spoken answer or a corrected transcript is not.
    private var unsaved: Bool {
        if hasReply { return true }
        guard let player else { return false }
        if player.mode == .recording || player.mode == .processing || player.localFeedback.edited { return true }
        return deck.feedbackPrompt(at: index) == .freeResponse && player.hasTake
    }
    private var masked: Bool { (card.gap != nil || isDue) && !revealed && !matched }
    private var responded: Bool {
        (player?.completedTurnCount ?? 0) > 0 || !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var ready: Bool {
        guard idle, !masked else { return false }
        if deck.kind == .routine {
            switch index {
            case 0: return player?.practice?.step == .speak
            case 1: return player?.hasTake == true
            case 2: return responded
            default: return false
            }
        }
        if deck.kind == .roleplay && deck.isDraft { return responded }
        return card.answer == nil || responded || revealed
    }

    private func text(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if deck.kind == .roleplay && index == 0 { turns }
            if deck.kind == .routine { instruction }
            if deck.kind == .reading && !deck.isDraft { passage }
            if let gap = card.gap, masked {
                cloze(gap)
            } else if masked, let recall = card.recall {
                Text(recall).font(SpeaklyWeb.readingFont)
                Button(text("Xem và nghe mẫu", "Reveal example")) { revealed = true }
                    .buttonStyle(SpeaklySecondaryButtonStyle()).controlSize(.large)
            } else {
                prompt
                if card.answer != nil || deck.kind == .roleplay { answer }
                if let player {
                    LearningControls(model: player, english: english,
                                     canRecord: !(deck.kind == .routine && index == 0),
                                     deviceVoice: true,
                                     canReviewOnline: card.webSentenceID != nil && shelf.session != nil,
                                     feedbackPrompt: deck.feedbackPrompt(at: index),
                                     feedbackSession: card.webSentenceID == nil ? nil : shelf.session,
                                     voiceSession: card.isDraft ? nil : shelf.session)
                    if deck.kind == .reply || deck.kind == .roleplay {
                        studyTools?.live(player, card.text, english).disabled(!idle)
                    }
                    if deck.kind == .reading, card.targetSounds != nil, let take = player.shareableTakeID {
                        studyTools?.score(player, card.text, english).id(take).disabled(!idle)
                    }
                }
            }
            actions
        }
        .task {
            if player == nil {
                draft = priorDraft
                let signal = shelf.onPractice, topic = card.webSentenceID
                let created = PracticeModel(store: LearningPromptStore(card: card), audio: shelf.makeAudio(card),
                                            window: deck.kind == .reading ? .longAnswer : .sentence, onCompletedTurn: { _ in signal?(topic) })
                player = created
                await created.load()
            }
        }
        .onChange(of: scenePhase) { _, state in
            if state == .background { player?.suspend() }
        }
        // A tab switch also lands here. Pause, but keep the reply and the take: moving to
        // another card or leaving the lesson already destroys this view's private state.
        .onDisappear { if exit?.discarding == true { player?.interrupt() } else { player?.suspend() } }
        .guardsExit(when: unsaved)
        .sheet(item: $wholePassage) { draft in
            LearningDraftSheet(kind: .reading, english: english, deck: draft, onPractice: shelf.onPractice, makeAudio: shelf.makeAudio)
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(text("Nhập xong", "Done typing")) { editing = false }
                    .accessibilityIdentifier("library.input.done")
            }
        }
    }

    private var turns: some View {
        Picker(text("Số lượt", "Turns"), selection: Binding(
            get: { total }, set: { setTurns($0) }
        )) {
            ForEach(3...5, id: \.self) { n in Text(text("\(n) lượt", "\(n) turns")).tag(n) }
        }
        .pickerStyle(.segmented)
        .disabled(!idle)
    }

    @ViewBuilder private var instruction: some View {
        switch index {
        case 0: Text(isDue ? text("Thử tự trả lời trước khi nghe mẫu.", "Recall your answer before listening.")
                           : text("Nghe câu mẫu từ đầu đến cuối.", "Listen to the full example."))
        case 1: Text(text("Nói theo, rồi nghe lại bản thu của bạn.", "Repeat the line and replay your recording."))
        default: Text(text("Tự trả lời bằng cách gõ hoặc ghi âm.", "Type or record your own answer."))
        }
    }

    private var passage: some View {
        Button {
            // A public passage only gets the bundled check when every sentence still matches.
            let lines = deck.cards.last?.answer == nil ? deck.cards[...] : deck.cards.dropLast()
            let text = lines.map(\.text).joined(separator: " ")
            wholePassage = LearningDraft.reading(text, wholeOnly: true)
        } label: {
            Label(text("Nghe và đọc cả đoạn", "Listen and read the full passage"),
                  systemImage: "text.book.closed").frame(minHeight: 44)
        }
        .disabled(!idle)
        .accessibilityIdentifier("library.whole")
    }

    private var prompt: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let level = card.level { Text(level).speaklyStep() }
            if matched { Label(text("Điền đúng!", "Correct!"), systemImage: "checkmark.circle") }
            if let phrase = card.phrase, let meaning = card.meaning {
                Text(phrase + " · " + meaning).font(.headline)
            }
            Text(card.text)
                .font(SpeaklyWeb.readingFont).foregroundStyle(SpeaklyWeb.ink).lineSpacing(3)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("library.prompt")
            if let ipa = card.ipa { Text("/\(ipa)/").foregroundStyle(SpeaklyWeb.muted) }
            if let vi = card.vi { Text(vi).foregroundStyle(SpeaklyWeb.bodyText) }
            if let tip = card.tip {
                Label(tip.title(english: english), systemImage: "lightbulb").font(.callout)
            }
            if card.gap != nil {
                Button(text("Điền lại", "Try the gap again")) {
                    draft = ""
                    matched = false
                    revealed = false
                    wrong = false
                }
                .buttonStyle(SpeaklyLinkButtonStyle()).disabled(!idle)
            }
            if deck.kind == .reading && !deck.isDraft, let words = card.targetSounds, !words.isEmpty {
                DisclosureGroup(text("Âm mẫu của từng từ", "Reference sounds by word")) {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker(text("Chọn từ", "Choose a word"), selection: $selectedTarget) {
                            ForEach(words.indices, id: \.self) { i in Text(words[i].word).tag(i) }
                        }.pickerStyle(.menu)
                        if words.indices.contains(selectedTarget) {
                            let word = words[selectedTarget]
                            Text(word.sounds.map { "/" + $0 + "/" }.joined(separator: "  "))
                            Button(text("Luyện từ này", "Practise this word")) {
                                wholePassage = LearningDraft.reading(word.word, wholeOnly: true)
                            }
                            .buttonStyle(SpeaklyLinkButtonStyle())
                            .disabled(!idle)
                        }
                        Text(text("Đây là âm mẫu trong từ điển Mỹ, không phải kết quả đo giọng bạn. Hãy nghe mẫu và bản thu để tự so sánh.",
                                  "These are US dictionary targets, not a measurement of your voice. Compare the example and your recording by ear."))
                            .font(.footnote)
                        Text("Pronunciada · CMUdict © Carnegie Mellon University").font(.caption)
                    }
                }.accessibilityIdentifier("reading.referenceSounds")
            }
            if deck.kind != .routine && !deck.isDraft {
                Button(action: bookmark) {
                    Label(saved ? text("Bỏ lưu câu", "Remove bookmark") : text("Lưu câu", "Bookmark"),
                          systemImage: saved ? "bookmark.fill" : "bookmark")
                }
                .buttonStyle(SpeaklyLinkButtonStyle()).accessibilityIdentifier("library.bookmark")
            }
        }
        .speaklyStudyCard()
    }

    private func entry(_ label: String, limit: Int) -> some View {
        TextField(label, text: $draft, axis: .vertical)
            .focused($editing).speaklyInput().lineLimit(1...6)
            .autocorrectionDisabled().textInputAutocapitalization(.never)
            .onChange(of: draft) { _, new in
                if new.count > limit { draft = String(new.prefix(limit)) }
                wrong = false
            }
            .accessibilityLabel(label).accessibilityIdentifier("library.input")
    }

    private func cloze(_ gap: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(gap).font(SpeaklyWeb.readingFont)
            if let meaning = card.meaning { Text(meaning) }
            entry(text("Điền cụm từ còn thiếu", "Fill in the missing phrase"), limit: 140)
            if wrong {
                Label(text("Chưa khớp. Thử lại hoặc xem đáp án.", "Not a match. Try again or reveal the answer."),
                      systemImage: "arrow.counterclockwise").font(.callout)
            }
            Button(text("Kiểm tra", "Check")) {
                editing = false
                matched = card.accepts(draft)
                wrong = !matched
                announceResult(matched ? text("Điền đúng!", "Correct!")
                                       : text("Chưa khớp. Thử lại hoặc xem đáp án.", "Not a match. Try again or reveal the answer."))
            }
            .buttonStyle(SpeaklyPrimaryButtonStyle()).controlSize(.large)
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button(text("Xem đáp án", "Reveal answer")) { editing = false; revealed = true }
                .buttonStyle(SpeaklyLinkButtonStyle())
        }
    }

    private var hints: [String] {
        var hints = [String]()
        if let goal = card.goal, !goal.isEmpty { hints.append(goal) }
        if let start = card.starter, !start.isEmpty { hints.append(start + "…") }
        if let answer = card.answer { hints.append(answer) }
        return hints
    }

    private var answer: some View {
        let hints = self.hints
        return VStack(alignment: .leading, spacing: 10) {
            entry(text("Gõ câu trả lời hoặc dùng micrô", "Type your reply or use the microphone"), limit: 600)
            ForEach(0..<min(hints.count, hintsSeen), id: \.self) { i in
                Text(hints[i]).font(.callout)
            }
            if hintsSeen < hints.count {
                Button(hintsSeen == hints.count - 1 ? text("Xem câu trả lời mẫu", "Show a model answer")
                                                   : text("Gợi ý", "Give me a hint")) {
                    hintsSeen += 1
                    revealed = hintsSeen == hints.count
                    if deck.kind == .routine { shelf.change { $0.usedHint(deck) } }
                }
                .buttonStyle(SpeaklyLinkButtonStyle()).accessibilityIdentifier("library.hint")
            }
            if !deck.isDraft {
                Text(text("Tự đối chiếu với gợi ý. Câu bạn viết không được lưu.",
                          "Compare your reply yourself. Your draft is not saved."))
                    .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
            }
        }
    }

    private var actions: some View {
        VStack(spacing: 8) {
            Button {
                onReply(draft, (player?.completedTurnCount ?? 0) > 0)
                advance()
            } label: {
                let last = index + 1 == total
                Text(last ? text("Hoàn thành", "Finish") : text("Tiếp theo", "Next"))
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(SpeaklyPrimaryButtonStyle()).disabled(!ready)
            .accessibilityIdentifier("library.next")
            if index > 0 {
                Button(text("Quay lại", "Back"), action: previous)
                    .buttonStyle(SpeaklyLinkButtonStyle()).disabled(!idle)
                    .accessibilityIdentifier("library.previous")
            }
        }
    }
}
#endif

#if os(iOS)
public struct StudyTools: Sendable {
    public let live: @MainActor @Sendable (PracticeModel, String, Bool) -> AnyView
    public let score: @MainActor @Sendable (PracticeModel, String, Bool) -> AnyView

    public init(live: @escaping @MainActor @Sendable (PracticeModel, String, Bool) -> AnyView,
                score: @escaping @MainActor @Sendable (PracticeModel, String, Bool) -> AnyView) {
        self.live = live
        self.score = score
    }
}

public extension EnvironmentValues {
    @Entry var studyTools: StudyTools? = nil
}
#endif
