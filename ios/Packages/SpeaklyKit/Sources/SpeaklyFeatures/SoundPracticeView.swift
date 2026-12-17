#if os(iOS)
import SpeaklyCore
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
    @State private var level = ""
    @State private var selectedID = ""
    @State private var session = SentencePractice()
    @State private var pendingRevealFocus: String?
    @AccessibilityFocusState(for: .voiceOver) private var feedbackFocused: Bool

    var body: some View {
        let group = data.drills.filter { $0.mode == mode.rawValue }
        let rows = group.filter { level.isEmpty || $0.level == level }
        let index = rows.firstIndex { $0.id == selectedID } ?? 0
        Form {
            Section {
                Picker(english ? "Level" : "Trình độ", selection: Binding(
                    get: { level }, set: { level = $0; select("") }
                )) {
                    Text(english ? "All levels" : "Tất cả").tag("")
                    ForEach(Set(group.map(\.level)).sorted(), id: \.self) { Text($0).tag($0) }
                }
                if rows.indices.contains(index) {
                    Picker(english ? "Sentence \(index + 1)/\(rows.count)" : "Câu \(index + 1)/\(rows.count)", selection: Binding(
                        get: { rows[index].id }, set: { select($0) }
                    )) {
                        ForEach(rows) { item in Text(item.phrase).tag(item.id) }
                    }
                    .pickerStyle(.navigationLink)
                }
            }
            .disabled(player.busy)

            if rows.indices.contains(index) {
                let row = rows[index]
                let info = english ? row.en : row.vi
                let chosen = session.answers[row.id]
                prompt(row, info, answered: chosen != nil)
                if let chosen {
                    feedback(row, info, chosen: chosen)
                } else {
                    choices(row, info)
                }
                Section(english ? "Say the whole sentence" : "Đọc cả câu") {
                    Text(row.phrase).font(.headline)
                    SelfComparison(english: english, player: player,
                                   sample: PronunciationSample(text: row.phrase, clip: row.clip), seconds: 12)
                }
                progress(rows, index: index)
            }
        }
        .navigationTitle(mode.title(english))
        .modifier(PracticeLifecycle(player: player))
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
        Section(row.level + " · " + mode.title(english)) {
            Text(marked(row, answered: answered)).font(.title3)
                .accessibilityLabel(row.phrase)
                .accessibilityIdentifier("sounds.sentence")
            if let meaning = info.meaning { Text(meaning).foregroundStyle(.secondary) }
            if mode == .rhythm {
                Text(english ? "Decide from the context. The sample may use a different rhythm."
                             : "Chọn theo tình huống. Câu mẫu có thể có nhịp khác.")
                    .font(.footnote)
            }
            Button(english ? "Listen" : "Nghe cả câu", systemImage: "speaker.wave.2") {
                player.play(PronunciationSample(text: row.phrase, clip: row.clip))
            }
            .disabled(player.busy)
            if player.error != nil { VoiceNotice(english: english, player: player) }
        }
    }

    @ViewBuilder
    private func choices(_ row: Drill, _ info: Drill.PromptInfo) -> some View {
        Section {
            if mode == .stress, let word = row.word {
                Text(english ? "Which syllable is stressed in “\(word)”?" : "Trong “\(word)”, bạn nhấn âm tiết nào?")
            } else {
                Text(info.focus)
            }
            ForEach(row.options) { option in
                Button(english ? option.en : option.vi) {
                    pendingRevealFocus = row.id
                    session.choose(option.value, for: row)
                }
                .accessibilityIdentifier("sounds.choice.\(option.value)")
            }
        }
        .disabled(player.busy)
    }

    @ViewBuilder
    private func feedback(_ row: Drill, _ info: Drill.PromptInfo, chosen: Int) -> some View {
        Section {
            let right = chosen == row.answer
            let result = right ? (english ? "Correct" : "Đúng rồi") : (english ? "Compare the two" : "So sánh hai lựa chọn")
            let target = row.options.first(where: { $0.value == row.answer })
            Label(result, systemImage: right ? "checkmark.circle" : "ear")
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
            if let annotation = revealedAnnotation(row) {
                Text(verbatim: annotation)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("sounds.annotation")
            }
            if let ipa = row.ipa { Text("/\(ipa)/") }
            Text(info.explanation)
            if let drill = info.drill { Text(drill) }
            if let focus = row.focusText {
                Button((english ? "Hear: " : "Nghe riêng: ") + focus, systemImage: "speaker.wave.2") {
                    player.play(PronunciationSample(text: focus, clip: row.focusClip), slow: true)
                }
                .disabled(player.busy)
            }
            if let source = row.source { PracticeReference(raw: source, english: english) }
        }
    }

    private func revealedAnnotation(_ row: Drill) -> String? {
        if mode == .linking, let joint = row.join, joint > 0, row.tokens.indices.contains(joint) {
            let left = row.tokens[joint - 1], right = row.tokens[joint]
            return english ? "Link \(left) to \(right)." : "Nối \(left) với \(right)."
        }
        let highlighted = row.tokens.enumerated().filter { row.marked.contains($0.offset) }.map(\.element)
        guard !highlighted.isEmpty else { return nil }
        let words = highlighted.joined(separator: ", ")
        switch mode {
        case .stress, .rhythm: return english ? "Emphasis: \(words)." : "Nhấn vào: \(words)."
        case .endings: return english ? "Listen for the endings in: \(words)." : "Chú ý âm cuối ở: \(words)."
        case .linking: return english ? "Highlighted words: \(words)." : "Các từ cần nghe kỹ: \(words)."
        }
    }

    @ViewBuilder
    private func progress(_ rows: [Drill], index: Int) -> some View {
        let answered = rows.filter { session.answers[$0.id] != nil }.count
        let right = rows.filter { session.answers[$0.id] == $0.answer }.count
        Section {
            Text(english ? "Answered \(answered)/\(rows.count) · \(right) correct"
                         : "Đã chọn \(answered)/\(rows.count) · Đúng \(right) câu")
                .accessibilityIdentifier("sounds.progress")
            if let next = session.next(in: rows, after: index) {
                if next != rows[index].id {
                    Button(english ? "Next unanswered sentence" : "Câu tiếp theo chưa làm") { select(next) }
                        .accessibilityIdentifier("sounds.next")
                }
            } else {
                Button(english ? "Practice this set again" : "Làm lại nhóm này") {
                    session.clear(rows)
                    select("")
                }
            }
        }
        .disabled(player.busy)
    }
}
#endif
