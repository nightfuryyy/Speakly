#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

enum DrillMode: String, CaseIterable {
    case stress, endings, linking, rhythm

    func title(_ english: Bool) -> String {
        switch self {
        case .stress: english ? "Word stress" : "Trọng âm từ"
        case .endings: english ? "Ending sounds" : "Âm cuối"
        case .linking: english ? "Linking" : "Nối âm"
        case .rhythm: english ? "Sentence rhythm" : "Nhịp câu"
        }
    }

    var icon: String {
        switch self {
        case .stress: "textformat.size.larger"
        case .endings: "text.append"
        case .linking: "link"
        case .rhythm: "metronome"
        }
    }
}

struct SoundPracticeView: View {
    typealias Drill = PronunciationCatalog.Drill
    let data: PronunciationCatalog
    let english: Bool
    let player: PronunciationPlayback
    let mode: DrillMode
    @Environment(ReviewModel.self) private var review: ReviewModel?
    @State private var level = ""
    @State private var selectedID = ""
    @State private var session = SentencePractice()
    @State private var pendingRevealFocus: String?
    @AccessibilityFocusState(for: .voiceOver) private var feedbackFocused: Bool

    var body: some View {
        let group = data.drills.filter { $0.mode == mode.rawValue }
        let rows = group.filter { level.isEmpty || $0.level == level }
        let index = rows.firstIndex { $0.id == selectedID } ?? 0
        ScrollViewReader { scroll in
            PronunciationPage {
                chooser(group, rows: rows, index: index)
                if rows.indices.contains(index) {
                    exercise(rows[index])
                        .id("sounds.exercise")
                    progress(rows, index: index)
                }
            }
            .onChange(of: selectedID) { _, _ in
                scroll.scrollTo("sounds.exercise", anchor: .top)
            }
        }
        .navigationTitle(mode.title(english))
        .modifier(PracticeLifecycle(player: player))
    }

    private func chooser(_ group: [Drill], rows: [Drill], index: Int) -> some View {
        PronunciationCard {
            PronunciationPairLayout {
                let levels: [PronunciationOption<String>] = [.init(id: "", title: english ? "All levels" : "Tất cả")]
                    + Set(group.map(\.level)).sorted().map { .init(id: $0, title: $0) }
                PronunciationSelector(title: english ? "Level" : "Trình độ", current: level,
                                      summary: level.isEmpty ? levels[0].title : level,
                                      groups: [.init(id: "levels", title: nil, rows: levels)],
                                      english: english, onOpen: pausePlayback) {
                    if level != $0 {
                        level = $0
                        select("")
                    }
                }
                .accessibilityIdentifier("sounds.level")
                if rows.indices.contains(index) {
                    PronunciationSelector(title: english ? "Sentence \(index + 1)/\(rows.count)" : "Câu \(index + 1)/\(rows.count)",
                                          current: rows[index].id, summary: rows[index].phrase,
                                          groups: [.init(id: "sentences", title: nil, rows: rows.map {
                                              .init(id: $0.id, title: $0.phrase)
                                          })], english: english, onOpen: pausePlayback) {
                        if rows[index].id != $0 { select($0) }
                    }
                    .accessibilityIdentifier("sounds.choose")
                }
            }
            PronunciationPace(english: english, disabled: player.busy || player.state == .playback)
        }
        .disabled(player.busy)
    }

    private func exercise(_ row: Drill) -> some View {
        let info = english ? row.en : row.vi
        let chosen = session.answers[row.id]
        return PronunciationCard(row.level + " · " + mode.title(english)) {
            PublicLessonSourceLabel(online: data.downloadedIDs.contains(row.id), english: english)
            prompt(row, info, answered: chosen != nil)
            Divider()
            if let chosen {
                feedback(row, info, chosen: chosen)
            } else {
                choices(row, info)
            }
            Divider()
            PronunciationGuideHeading(title: english ? "Say the whole sentence" : "Ghép câu", icon: "text.alignleft")
            Text(row.phrase).font(.headline)
            SelfComparison(english: english, player: player,
                           sample: PronunciationSample(text: row.phrase, clip: row.clip), seconds: 12)
        }
    }

    private var pace: SamplePace { review?.page?.pace ?? .normal }

    private func pausePlayback() {
        if player.state == .playback { player.cancel() }
    }

    private func select(_ id: String) {
        player.cancel(clear: true)
        pendingRevealFocus = nil
        feedbackFocused = false
        selectedID = id
    }

    private func marked(_ row: Drill, answered: Bool) -> AttributedString {
        let marked = answered ? row.marked : row.hints
        var phrase = AttributedString("")
        for (i, token) in row.tokens.enumerated() {
            if i > 0 { phrase += AttributedString(answered && row.join == i ? "‿" : " ") }
            var word = AttributedString(token)
            if marked.contains(i) {
                word.inlinePresentationIntent = .stronglyEmphasized
                word.underlineStyle = .single
            }
            phrase += word
        }
        return phrase
    }

    @ViewBuilder
    private func prompt(_ row: Drill, _ info: Drill.PromptInfo, answered: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(marked(row, answered: answered)).font(.title3)
                .accessibilityLabel(row.phrase)
                .accessibilityIdentifier("sounds.sentence")
            if let meaning = info.meaning { Text(meaning).foregroundStyle(SpeaklyWeb.muted) }
            if mode == .rhythm {
                Text(english ? "Decide from the context. The sample may use a different rhythm."
                             : "Chọn theo tình huống. Câu mẫu có thể có nhịp khác.")
                    .font(.footnote)
            }
            Button(english ? "Listen" : "Nghe cả câu", systemImage: "speaker.wave.2") {
                player.play(PronunciationSample(text: row.phrase, clip: row.clip), pace: pace, at: .quiz)
            }
            .buttonStyle(PronunciationActionStyle(primary: true))
            .disabled(player.busy)
            PronunciationSourceNote(source: player.source(for: PronunciationSample(text: row.phrase, clip: row.clip)), english: english)
            PronunciationStatus(english: english, player: player, location: .quiz)
        }
    }

    @ViewBuilder
    private func choices(_ row: Drill, _ info: Drill.PromptInfo) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PronunciationGuideHeading(title: english ? "Focus your listening" : "Chọn điểm cần nghe", icon: "ear")
            if mode == .stress, let word = row.word {
                Text(english ? "Which syllable is stressed in “\(word)”?" : "Trong “\(word)”, bạn nhấn âm tiết nào?")
            } else {
                Text(info.focus)
            }
            PronunciationPairLayout {
                ForEach(row.options) { option in
                    Button(english ? option.en : option.vi) {
                        pendingRevealFocus = row.id
                        session.choose(option.value, for: row)
                    }
                    .buttonStyle(PronunciationActionStyle())
                    .accessibilityIdentifier("sounds.choice.\(option.value)")
                }
            }
        }
        .disabled(player.busy)
    }

    @ViewBuilder
    private func feedback(_ row: Drill, _ info: Drill.PromptInfo, chosen: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PronunciationGuideHeading(title: english ? "Hear and self-correct" : "Tự sửa", icon: "ear")
            let right = chosen == row.answer
            let result = right ? (english ? "Correct" : "Đúng rồi") : (english ? "Compare the two" : "So sánh hai lựa chọn")
            let target = row.options.first(where: { $0.value == row.answer })
            Text(verbatim: result)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
                .accessibilityLabel(target.map {
                    result + (english ? ". Target: \($0.en)" : ". Đáp án: \($0.vi)")
                } ?? result)
                .accessibilityFocused($feedbackFocused)
                .accessibilityIdentifier("sounds.feedback")
                .task(id: pendingRevealFocus) {
                    guard pendingRevealFocus == row.id else { return }
                    // The choices are gone after reveal; give VoiceOver a stable next element.
                    await Task.yield()
                    guard !Task.isCancelled, pendingRevealFocus == row.id else { return }
                    feedbackFocused = true
                }
            if !right, let pick = row.options.first(where: { $0.value == chosen }) {
                CoachingStep(title: english ? "You chose" : "Bạn chọn", text: english ? pick.en : pick.vi)
            }
            if let answer = row.options.first(where: { $0.value == row.answer }) {
                CoachingStep(title: english ? "Target" : "Đáp án", text: english ? answer.en : answer.vi)
            }
            if let annotation = row.revealedAnnotation(english: english) {
                Text(verbatim: annotation)
                    .foregroundStyle(SpeaklyWeb.muted)
                    .accessibilityIdentifier("sounds.annotation")
            }
            if let ipa = row.ipa { Text("/\(ipa)/") }
            Text(info.explanation)
            if let focus = row.focusText {
                Button((english ? "Hear: " : "Nghe riêng: ") + focus, systemImage: "speaker.wave.2") {
                    player.play(PronunciationSample(text: focus, clip: row.focusClip),
                                pace: pace == .half ? .half : .relaxed, at: .coaching)
                }
                .buttonStyle(PronunciationActionStyle())
                .disabled(player.busy)
                PronunciationSourceNote(source: player.source(for: PronunciationSample(text: focus, clip: row.focusClip)), english: english)
                PronunciationStatus(english: english, player: player, location: .coaching)
            }
            if info.drill != nil || row.source != nil {
                PronunciationGuideDisclosure(english ? "More guidance" : "Hướng dẫn thêm") {
                    if let drill = info.drill { Text(drill) }
                    if let source = row.source { PracticeReference(raw: source, english: english) }
                }
            }
        }
    }

    @ViewBuilder
    private func progress(_ rows: [Drill], index: Int) -> some View {
        let answered = rows.filter { session.answers[$0.id] != nil }.count
        let right = rows.filter { session.answers[$0.id] == $0.answer }.count
        PronunciationCard(english ? "Progress" : "Tiến độ luyện") {
            Text(english ? "Answered \(answered)/\(rows.count) · \(right) correct"
                         : "Đã chọn \(answered)/\(rows.count) · Đúng \(right) câu")
                .accessibilityIdentifier("sounds.progress")
            if let next = session.next(in: rows, after: index) {
                if next != rows[index].id {
                    Button(english ? "Next unanswered sentence" : "Câu tiếp theo chưa làm") { select(next) }
                        .buttonStyle(PronunciationActionStyle(primary: true))
                        .accessibilityIdentifier("sounds.next")
                }
            } else {
                Button(english ? "Practice this set again" : "Làm lại nhóm này") {
                    session.clear(rows)
                    select("")
                }
                .buttonStyle(PronunciationActionStyle())
            }
        }
        .disabled(player.busy)
    }
}
#endif
