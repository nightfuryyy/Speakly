#if os(iOS)
import Accessibility
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

@MainActor
struct StudioExerciseScreen: View {
    let exercise: StudioExercise
    let english: Bool
    let media: (any MediaPracticeService)?
    @Environment(\.scenePhase) private var scenePhase
    @State private var answers: [Int: Int] = [:]
    @State private var checked: Set<Int> = []
    @State private var written: [Int: String] = [:]
    @State private var corrections: [Int: MediaDictation] = [:]
    @State private var inputErrors: Set<Int> = []
    @State private var audioWork: Task<Void, Never>?
    @State private var playing: Clip?
    @State private var failed: Clip?
    @State private var generation: UInt64 = 0
    @State private var topicIndex = 0
    @State private var listenFirst = true
    @State private var topicRevealed = false
    @State private var choosingTopic = false

    private struct Clip: Equatable {
        let id: String
        let name: String
    }

    private func copy(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        SpeaklyForm {
            Section {
                Text(exercise.mode.title(english: english) + " · " + exercise.level.rawValue)
                if media == nil {
                    Text(copy("Chưa có trình phát âm thanh thiết bị.", "Device audio is not available."))
                        .foregroundStyle(SpeaklyWeb.muted)
                }
            }
            exerciseRows
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { audioControls }
        .navigationTitle(english ? exercise.title.english : exercise.title.vietnamese)
        .navigationBarTitleDisplayMode(.inline)
        // Keep item navigation reachable while the answer expands or playback changes the inset.
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if case .topic(let terms) = exercise.activity, terms.indices.contains(topicIndex) {
                    Button { choosingTopic = true } label: {
                        Label(copy("Chọn mục", "Choose an item"), systemImage: "list.number")
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityValue(topicLabel(topicIndex, terms: terms))
                    .accessibilityIdentifier("studio.topic.picker")
                }
            }
        }
        .sheet(isPresented: $choosingTopic) {
            if case .topic(let terms) = exercise.activity {
                topicChoices(terms)
            }
        }
        .onDisappear { stop(clearError: true) }
        .onChange(of: scenePhase) { _, phase in if phase != .active { stop(clearError: true) } }
    }

    @ViewBuilder private var audioControls: some View {
        if let playing {
            audioPanel {
                Text(copy("Đang phát: \(playing.name)", "Playing: \(playing.name)"))
                    .font(.subheadline)
                Button {
                    stop()
                } label: {
                    Label(copy("Dừng âm thanh đang phát", "Stop current audio"), systemImage: "stop.fill")
                        .frame(minHeight: 44, alignment: .leading)
                }
                .accessibilityIdentifier("studio.audio.stop")
            }
        } else if let failed {
            audioPanel {
                Text(audioError(for: failed))
                    .font(.subheadline)
                    .accessibilityIdentifier("studio.audio.error")
                Button {
                    self.failed = nil
                } label: {
                    Text(copy("Đóng thông báo âm thanh", "Dismiss audio message"))
                        .frame(minHeight: 44, alignment: .leading)
                }
            }
        }
    }

    private func audioPanel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)
            .padding(.top, 8)
            .background(SpeaklyWeb.surface)
    }

    @ViewBuilder private var exerciseRows: some View {
        switch exercise.activity {
        case .topic(let terms):
            topicPractice(terms)
        case .drill(let drill):
            Section {
                bilingual(drill.instruction, name: copy("hướng dẫn", "instructions"))
                TextField(copy("Thử viết câu trả lời", "Try writing your answer"),
                          text: answer(0), axis: .vertical).lineLimit(2...6)
                DisclosureGroup(copy("Câu mẫu và mẹo", "Example and tip")) {
                    let sample = copy("câu mẫu", "example sentence")
                    bilingual(drill.example, name: sample)
                    hear(.speak(drill.example.english), clip: Clip(id: "drill.example", name: sample))
                    bilingual(drill.tip, name: copy("mẹo", "tip"))
                }
                if exercise.mode == .pronunciation {
                    Text(copy("Giọng thiết bị để nghe mẫu, bài này không chấm phát âm.",
                              "Device speech provides a sample; this drill does not score pronunciation."))
                        .foregroundStyle(SpeaklyWeb.muted)
                }
            }
        case .reading(let passage, let questions):
            Section {
                let name = copy("bài đọc", "passage")
                bilingual(passage, name: name)
                hear(.speak(passage.english), clip: Clip(id: "reading.passage", name: name))
            }
            quizRows(questions)
        case .test(let questions):
            quizRows(questions)
        case .vocabulary(let cards):
            ForEach(Array(cards.enumerated()), id: \.offset) { index, card in
                Section {
                    hear(.speak(card.word), clip: Clip(id: "vocabulary.word.\(index)", name: copy("từ \(card.word), mục \(index + 1)", "word \(card.word), item \(index + 1)")))
                    DisclosureGroup(copy("Xem nghĩa và ví dụ của \(card.word)", "Reveal meaning and example for \(card.word)")) {
                        bilingual(card.meaning, name: copy("nghĩa mục \(index + 1)", "meaning of item \(index + 1)"))
                        let sample = copy("câu mẫu mục \(index + 1)", "example sentence for item \(index + 1)")
                        bilingual(card.example, name: sample)
                        hear(.speak(card.example.english), clip: Clip(id: "vocabulary.example.\(index)", name: sample))
                    }
                } header: { Text(verbatim: card.word) }
            }
        case .dictation(let pairs):
            ForEach(Array(pairs.enumerated()), id: \.offset) { index, pair in
                Section {
                    let name = copy("câu \(index + 1)", "sentence \(index + 1)")
                    hear(.speak(pair.english), clip: Clip(id: "dictation.\(index)", name: name))
                    TextField(copy("Chép câu \(index + 1)", "Transcribe sentence \(index + 1)"),
                              text: answer(index), axis: .vertical)
                        .lineLimit(2...5)
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                        .accessibilityIdentifier("studio.dictation.answer.\(index)")
                    check(pair.english, index: index, name: name)
                    DisclosureGroup(copy("Hiện câu mẫu \(index + 1)", "Reveal sentence \(index + 1)")) {
                        bilingual(pair, name: name)
                    }
                } header: { Text(copy("Câu \(index + 1)", "Sentence \(index + 1)")) }
            }
        case .song(let song):
            Section {
                hear(.melody(MediaMelody(bpm: 96, rows: song.notes), line: nil),
                     clip: Clip(id: "song.backing", name: copy("nhạc đệm", "instrumental backing")))
                Text(copy("Nhạc đệm không có giọng hát; có thể nghe lời bằng giọng đọc thiết bị.",
                          "The backing track has no vocals; lyrics can be read aloud by the device."))
                    .foregroundStyle(SpeaklyWeb.muted)
            }
            ForEach(Array(song.lines.enumerated()), id: \.offset) { index, pair in
                Section {
                    let name = copy("lời dòng \(index + 1)", "lyrics on line \(index + 1)")
                    let masked = song.lineWithBlank(at: index)
                    Text(verbatim: masked)
                        .accessibilityLabel(masked.replacingOccurrences(of: "_____", with: copy("chỗ trống", "blank")))
                    hear(.speak(pair.english), clip: Clip(id: "song.lyric.\(index)", name: name))
                    if let blank = song.blankWord(in: index) {
                        TextField(copy("Từ còn thiếu ở dòng \(index + 1)", "Missing word on line \(index + 1)"),
                                  text: answer(index))
                            .autocorrectionDisabled().textInputAutocapitalization(.never)
                            .accessibilityIdentifier("studio.song.answer.\(index)")
                        check(blank, index: index, name: copy("dòng \(index + 1)", "line \(index + 1)"))
                    }
                    DisclosureGroup(copy("Hiện lời và bản dịch dòng \(index + 1)", "Reveal lyric and translation on line \(index + 1)")) {
                        bilingual(pair, name: name)
                    }
                } header: { Text(copy("Dòng \(index + 1)", "Line \(index + 1)")) }
            }
        }
    }

    @ViewBuilder private func topicPractice(_ terms: [StudioExercise.Term]) -> some View {
        if terms.indices.contains(topicIndex) {
            let index = topicIndex
            let item = terms[index]
            let number = index + 1
            let sample = copy("câu mẫu mục \(number)", "example sentence for item \(number)")
            Section {
                LabeledSwitchRow(title: copy("Nghe trước, ẩn tiếng Anh", "Listen first, hide English"),
                                 identifier: "studio.topic.listenFirst", isOn: Binding(
                                    get: { listenFirst }, set: { listenFirst = $0; topicRevealed = false }
                                 ))
            } header: { Text(copy("Luyện theo danh sách", "Practise the list")) }
            Section {
                Text(verbatim: copy("Mục \(number)/\(terms.count)", "Item \(number)/\(terms.count)"))
                    .font(.headline)
                    .accessibilityIdentifier("studio.topic.position")
                Text(copy("Nghe câu mẫu, đọc theo thành tiếng rồi mở xem nội dung. Bài này không chấm phát âm.",
                          "Listen, repeat aloud, then check the text. This exercise does not score pronunciation."))
                hear(.speak(item.sentence.english), clip: Clip(id: "topic.example.\(index)", name: sample))
                if listenFirst {
                    Button(topicRevealed ? copy("Ẩn nội dung", "Hide text") : copy("Hiện nội dung", "Reveal text")) {
                        topicRevealed.toggle()
                    }
                    .accessibilityIdentifier("studio.topic.reveal")
                }
                HStack {
                    Button(copy("Mục trước", "Previous item")) { selectTopic(index - 1, count: terms.count) }
                        .disabled(index == 0)
                        .accessibilityIdentifier("studio.topic.previous")
                    Spacer()
                    Button(copy("Mục tiếp", "Next item")) { selectTopic(index + 1, count: terms.count) }
                        .disabled(number == terms.count)
                        .accessibilityIdentifier("studio.topic.next")
                }
                .buttonStyle(SpeaklySecondaryButtonStyle())
            }
            if !listenFirst || topicRevealed {
                Section {
                    Text(verbatim: item.word).font(.headline)
                    Text(verbatim: item.meaningVI)
                    bilingual(item.sentence, name: sample)
                        .id(index) // A new item starts with its translation folded.
                    // Use a numbered name even for fixed playback/error panels: hiding the card
                    // must not leave its answer in either the visible or accessibility label.
                    let word = copy("từ hoặc cụm từ ở mục \(number)", "word or phrase for item \(number)")
                    hear(.speak(item.word), clip: Clip(id: "topic.word.\(index)", name: word), speed: 0.9)
                }
            }
        }
    }

    // Never build unchosen answer labels in listen-first mode, even after
    // revealing the current item. A scrollable sheet also keeps the last
    // item reachable with large text instead of depending on a compact menu.
    private func topicLabel(_ index: Int, terms: [StudioExercise.Term]) -> String {
        let number = index + 1
        return listenFirst ? copy("Mục \(number)", "Item \(number)") : "\(number). \(terms[index].word)"
    }

    private func topicChoices(_ terms: [StudioExercise.Term]) -> some View {
        NavigationStack {
            List(terms.indices, id: \.self) { index in
                let label = topicLabel(index, terms: terms)
                Button {
                    selectTopic(index, count: terms.count)
                    choosingTopic = false
                } label: {
                    HStack {
                        Text(verbatim: label)
                        Spacer()
                        if index == topicIndex {
                            Image(systemName: "checkmark").accessibilityHidden(true)
                        }
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(label)
                .accessibilityAddTraits(index == topicIndex ? .isSelected : [])
                .accessibilityIdentifier("studio.topic.option.\(index)")
                .listRowBackground(SpeaklyWeb.surface)
            }
            .speaklyStudyPage()
            .navigationTitle(copy("Chọn mục", "Choose an item"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(copy("Hủy", "Cancel")) { choosingTopic = false }
                        .accessibilityIdentifier("studio.topic.cancelPicker")
                }
            }
        }
    }

    private func selectTopic(_ index: Int, count: Int) {
        guard (0..<count).contains(index) else { return }
        stop(clearError: true)
        topicIndex = index
        topicRevealed = false
    }

    @ViewBuilder private func quizRows(_ questions: [StudioExercise.Question]) -> some View {
        ForEach(Array(questions.enumerated()), id: \.offset) { index, question in
            Section {
                Text(verbatim: question.prompt).font(.headline)
                ForEach(Array(question.choices.enumerated()), id: \.offset) { option, choice in
                    Button {
                        answers[index] = option
                    } label: {
                        Label(choice, systemImage: answers[index] == option ? "checkmark.circle.fill" : "circle")
                    }
                    .disabled(checked.contains(index))
                    .accessibilityLabel(copy("Câu \(index + 1), lựa chọn \(option + 1): \(choice)",
                                             "Question \(index + 1), option \(option + 1): \(choice)"))
                    .accessibilityAddTraits(answers[index] == option ? .isSelected : [])
                    .accessibilityIdentifier("studio.quiz.choice.\(index).\(option)")
                }
                if checked.contains(index) {
                    Text(answers[index] == question.correct ? copy("Đúng", "Correct") : copy("Chưa đúng", "Not quite"))
                        .font(.headline)
                    Text(verbatim: question.choices[question.correct])
                    bilingual(question.explanation, name: copy("giải thích câu \(index + 1)", "explanation for question \(index + 1)"))
                    Button(copy("Thử lại", "Try again")) {
                        answers.removeValue(forKey: index)
                        checked.remove(index)
                    }
                    .accessibilityLabel(copy("Thử lại câu \(index + 1)", "Retry question \(index + 1)"))
                } else {
                    Button(copy("Kiểm tra", "Check")) {
                        checked.insert(index)
                        announceResult((answers[index] == question.correct ? copy("Đúng. ", "Correct. ") : copy("Chưa đúng. Đáp án: ", "Not quite. Answer: "))
                                       + question.choices[question.correct])
                    }
                        .disabled(answers[index] == nil)
                        .accessibilityLabel(copy("Kiểm tra câu \(index + 1)", "Check question \(index + 1)"))
                        .accessibilityIdentifier("studio.quiz.check.\(index)")
                }
            }
        }
    }

    private func bilingual(_ pair: StudioExercise.Pair, name: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: pair.english)
            DisclosureGroup {
                Text(verbatim: pair.vietnamese).foregroundStyle(SpeaklyWeb.muted)
            } label: {
                Text(copy("Bản dịch tiếng Việt", "Vietnamese translation"))
                    .accessibilityLabel(copy("Bản dịch tiếng Việt của \(name)", "Vietnamese translation of \(name)"))
            }
        }
    }

    @ViewBuilder private func hear(_ sound: MediaSound, clip: Clip, speed: Double = 1) -> some View {
        if media != nil {
            let active = playing?.id == clip.id
            let retry = failed?.id == clip.id
            let label = active ? copy("Dừng nghe \(clip.name)", "Stop \(clip.name)")
                : retry ? copy("Nghe lại \(clip.name)", "Retry \(clip.name)") : copy("Nghe \(clip.name)", "Play \(clip.name)")
            Button {
                if active { stop() } else { play(sound, clip: clip, speed: speed) }
            } label: {
                Label(label, systemImage: active ? "stop.fill" : "speaker.wave.2")
                    .frame(minHeight: 44, alignment: .leading)
            }
            .accessibilityIdentifier("studio.audio.\(clip.id)")
        }
    }

    private func answer(_ index: Int) -> Binding<String> {
        Binding(get: { written[index] ?? "" }, set: { candidate in
            written[index] = String(candidate.prefix(900))
            corrections.removeValue(forKey: index)
            inputErrors.remove(index)
        })
    }

    @ViewBuilder private func check(_ text: String, index: Int, name: String) -> some View {
        Button(copy("Kiểm tra", "Check")) {
            do {
                let graded = try MediaDictation.check([text], answer: written[index] ?? "")
                corrections[index] = graded
                announceResult(copy("Đúng \(graded.score)%", "\(graded.score)% correct"))
                inputErrors.remove(index)
            } catch {
                corrections.removeValue(forKey: index)
                inputErrors.insert(index)
            }
        }
        .disabled(written[index]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        .accessibilityLabel(copy("Kiểm tra \(name)", "Check \(name)"))
        .accessibilityIdentifier("studio.text.check.\(index)")
        if inputErrors.contains(index) {
            Text(copy("Chưa kiểm tra được. Rút ngắn câu trả lời rồi thử lại.",
                      "Could not check this. Shorten your answer and try again."))
                .foregroundStyle(SpeaklyWeb.muted)
        }
        if let result = corrections[index] {
            Text(copy("Đúng \(result.score)%", "\(result.score)% correct")).font(.headline)
            DictationCorrections(result, english: english, identifier: "studio.text.corrections.\(index)")
        }
    }

    private func play(_ sound: MediaSound, clip: Clip, speed: Double) {
        guard let media else { return }
        stop(clearError: true)
        let ticket = generation
        playing = clip
        audioWork = Task { @MainActor in
            defer {
                if generation == ticket {
                    playing = nil
                    audioWork = nil
                }
            }
            do { try await media.play(sound, speed: speed) }
            catch is CancellationError { }
            catch {
                guard generation == ticket, !Task.isCancelled else { return }
                failed = clip
                AccessibilityNotification.Announcement(audioError(for: clip)).post()
            }
        }
    }

    private func stop(clearError: Bool = false) {
        generation &+= 1
        let wasPlaying = audioWork != nil
        audioWork?.cancel()
        audioWork = nil
        playing = nil
        if wasPlaying { media?.stop() }
        if clearError { failed = nil }
    }

    private func audioError(for clip: Clip) -> String {
        copy("Không phát được \(clip.name). Dùng nút nghe ở mục đó để thử lại.",
             "Could not play \(clip.name). Use its play button to try again.")
    }
}
#endif
