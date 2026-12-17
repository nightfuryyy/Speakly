#if os(iOS)
import Foundation
import SpeaklyCore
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
    @State private var audioWork: Task<Void, Never>?
    @State private var audioStatus: String?

    private func copy(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        Form {
            Section {
                Text(exercise.mode.title(english: english) + " · " + exercise.level.rawValue)
                if media == nil {
                    Text(copy("Chưa có trình phát âm thanh thiết bị.", "Device audio is not available."))
                        .foregroundStyle(.secondary)
                }
                if let audioStatus { Text(audioStatus).foregroundStyle(.secondary) }
                if audioWork != nil {
                    Button(copy("Dừng nghe", "Stop playback"), action: stop)
                }
            }
            exerciseRows
        }
        .navigationTitle(english ? exercise.title.english : exercise.title.vietnamese)
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear(perform: stop)
        .onChange(of: scenePhase) { _, phase in if phase != .active { stop() } }
    }

    @ViewBuilder private var exerciseRows: some View {
        switch exercise.activity {
        case .topic(let terms):
            ForEach(Array(terms.enumerated()), id: \.offset) { _, term in
                Section {
                    hear(term.word, title: copy("Nghe từ", "Hear term"))
                    bilingual(term.sentence)
                    hear(term.sentence.english)
                } header: { Text(verbatim: term.word + " · " + term.meaningVI) }
            }
        case .drill(let drill):
            Section {
                bilingual(drill.instruction)
                TextField(copy("Thử viết câu trả lời", "Try writing your answer"),
                          text: answer(0), axis: .vertical).lineLimit(2...6)
                DisclosureGroup(copy("Câu mẫu và mẹo", "Example and tip")) {
                    bilingual(drill.example)
                    hear(drill.example.english)
                    bilingual(drill.tip)
                }
                if exercise.mode == .pronunciation {
                    Text(copy("Giọng thiết bị để nghe mẫu, bài này không chấm phát âm.",
                              "Device speech provides a sample; this drill does not score pronunciation."))
                        .foregroundStyle(.secondary)
                }
            }
        case .reading(let passage, let questions):
            Section {
                bilingual(passage)
                hear(passage.english, title: copy("Nghe bài đọc", "Hear passage"))
            }
            quizRows(questions)
        case .test(let questions):
            quizRows(questions)
        case .vocabulary(let cards):
            ForEach(Array(cards.enumerated()), id: \.offset) { _, card in
                Section {
                    hear(card.word, title: copy("Nghe từ", "Hear word"))
                    DisclosureGroup(copy("Xem nghĩa và ví dụ", "Reveal meaning and example")) {
                        bilingual(card.meaning)
                        bilingual(card.example)
                        hear(card.example.english)
                    }
                } header: { Text(verbatim: card.word) }
            }
        case .dictation(let pairs):
            ForEach(Array(pairs.enumerated()), id: \.offset) { index, pair in
                Section {
                    hear(pair.english, title: copy("Nghe câu", "Listen to sentence"))
                    TextField(copy("Chép câu bạn nghe", "Transcribe what you hear"),
                              text: answer(index), axis: .vertical)
                        .lineLimit(2...5)
                    check(pair.english, at: index)
                    DisclosureGroup(copy("Hiện câu mẫu", "Reveal sentence")) { bilingual(pair) }
                } header: { Text(copy("Câu \(index + 1)", "Sentence \(index + 1)")) }
            }
        case .song(let song):
            Section {
                if media != nil {
                    Button(copy("Nghe nhạc đệm", "Play instrumental backing")) {
                        play(.melody(MediaMelody(bpm: 96, rows: song.notes), line: nil))
                    }
                }
                Text(copy("Nhạc đệm không có giọng hát; có thể nghe lời bằng giọng đọc thiết bị.",
                          "The backing track has no vocals; lyrics can be read aloud by the device."))
                    .foregroundStyle(.secondary)
            }
            ForEach(Array(song.lines.enumerated()), id: \.offset) { index, pair in
                Section {
                    Text(verbatim: song.lineWithBlank(at: index))
                    hear(pair.english, title: copy("Nghe lời dòng này", "Hear this lyric"))
                    if let blank = song.blankWord(in: index) {
                        TextField(copy("Từ còn thiếu", "Missing word"), text: answer(index))
                        check(blank, at: index)
                    }
                    DisclosureGroup(copy("Hiện lời và bản dịch", "Reveal lyric and translation")) { bilingual(pair) }
                } header: { Text(copy("Dòng \(index + 1)", "Line \(index + 1)")) }
            }
        }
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
                    .accessibilityAddTraits(answers[index] == option ? .isSelected : [])
                }
                if checked.contains(index) {
                    Text(answers[index] == question.correct ? copy("Đúng", "Correct") : copy("Chưa đúng", "Not quite"))
                        .font(.headline)
                    Text(verbatim: question.choices[question.correct])
                    bilingual(question.explanation)
                    Button(copy("Thử lại", "Try again")) {
                        answers.removeValue(forKey: index)
                        checked.remove(index)
                    }
                } else {
                    Button(copy("Kiểm tra", "Check")) { _ = checked.insert(index) }
                        .disabled(answers[index] == nil)
                }
            }
        }
    }

    private func bilingual(_ pair: StudioExercise.Pair) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: pair.english)
            DisclosureGroup(copy("Bản dịch tiếng Việt", "Vietnamese translation")) {
                Text(verbatim: pair.vietnamese).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private func hear(_ text: String, title: String? = nil) -> some View {
        if media != nil {
            Button(title ?? copy("Nghe mẫu", "Hear example")) { play(.speak(text)) }
        }
    }

    private func answer(_ index: Int) -> Binding<String> {
        Binding(get: { written[index] ?? "" }, set: { candidate in
            written[index] = String(candidate.prefix(900))
            corrections.removeValue(forKey: index)
        })
    }

    @ViewBuilder private func check(_ text: String, at index: Int) -> some View {
        Button(copy("Kiểm tra", "Check")) {
            corrections[index] = try? MediaDictation.check([text], answer: written[index] ?? "")
        }.disabled(written[index]?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        if let result = corrections[index] {
            Text(copy("Đúng \(result.score)%", "\(result.score)% correct")).font(.headline)
            ForEach(Array(result.corrections.enumerated()), id: \.offset) { _, edit in
                Text(verbatim: (edit.actual ?? "∅") + " → " + (edit.expected ?? "∅"))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func play(_ sound: MediaSound) {
        guard let media else { return }
        stop()
        audioStatus = nil
        audioWork = Task { @MainActor in
            do { try await media.play(sound, speed: 1) }
            catch {
                if !Task.isCancelled {
                    audioStatus = copy("Không phát được âm thanh. Hãy thử lại.", "Could not play audio. Try again.")
                }
            }
            if !Task.isCancelled { audioWork = nil }
        }
    }

    private func stop() {
        audioWork?.cancel()
        audioWork = nil
        media?.stop()
    }
}
#endif
