#if os(iOS)
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

struct MediaSongScreen: View {
    let song: MediaLibrary.Song
    let session: MediaSession
    let english: Bool
    let initialLine: Int?
    let review: ReviewModel?
    @AppStorage("speakly.media.lastBundledSong") private var recentSong = ""
    @State private var didScrollToLine = false
    @Environment(\.scenePhase) private var phase
    @State private var mode = 0
    @State private var translated = true
    @State private var revealed = Set<Int>()
    @State private var answers: [Int: String] = [:]
    @State private var cardDraft: ReviewCard?

    init(song: MediaLibrary.Song, session: MediaSession, english: Bool, initialLine: Int? = nil,
         review: ReviewModel? = nil) {
        self.song = song; self.session = session; self.english = english
        self.initialLine = initialLine.flatMap { song.lines.indices.contains($0) ? $0 : nil }
        self.review = review
    }

    private func lineAnchor(_ index: Int) -> String { "lyric." + song.id + "." + String(index) }

    private var correct: Int {
        song.cloze.filter { answers[$0.lineIndex] == $0.answer }.count
    }

    var body: some View {
        ScrollViewReader { proxy in
            songList
                .task(id: initialLine) {
                    guard !didScrollToLine, let initialLine else { return }
                    // Let the list register its sections before requesting a scroll.
                    await Task.yield()
                    guard !Task.isCancelled else { return }
                    proxy.scrollTo(lineAnchor(initialLine), anchor: .top)
                    didScrollToLine = true
                }
        }
        .navigationTitle(song.level + (english ? " · Songs" : " · Bài hát"))
        .onAppear { if !MediaLibrary.isPublic(song.id), recentSong != song.id { recentSong = song.id } }
        .onDisappear { session.stop() }
        .onChange(of: phase) { _, state in if state != .active { session.stop() } }
        .sheet(item: $cardDraft) { draft in
            if let review { ReviewEditor(model: review, card: draft, english: english) }
        }
    }

    private var songList: some View {
        SpeaklyList {
            Section {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "music.note").foregroundStyle(SpeaklyWeb.accent).accessibilityHidden(true)
                    SpeaklyDisplay(song.title, style: .title2)
                }
                PublicLessonSourceLabel(online: MediaLibrary.isPublic(song.id), english: english)
                Picker(english ? "Practice" : "Cách học", selection: $mode) {
                    Text(english ? "Lyrics" : "Xem lời").tag(0)
                    Text(english ? "Recall" : "Tự nhớ").tag(1)
                    Text(english ? "Fill the gap" : "Điền từ").tag(2)
                }
                .accessibilityIdentifier("media.song.mode")
                .onChange(of: mode) { _, _ in session.stop() }
                Toggle(english ? "Vietnamese translation" : "Bản dịch tiếng Việt", isOn: $translated)
                MediaControls(session: session, english: english)
                if let melody = song.melody {
                    MediaPlay(session: session, id: song.id + ".all", source: .melody(melody, line: nil),
                              label: english ? "Play instrumental" : "Nghe giai điệu", english: english)
                }
                MediaPlay(session: session, id: song.id + ".speech",
                          source: .speak(song.lines.map(\.en).joined(separator: "\n")),
                          label: english ? "Read all lyrics aloud" : "Đọc toàn bộ lời", english: english)
            } footer: {
                if song.melody != nil {
                    Text(english ? "The included melody is instrumental. Lyrics use the device’s speaking voice; no vocal recording is bundled."
                                 : "Giai điệu đi kèm là nhạc không lời. Lời bài dùng giọng máy đọc, không phải giọng hát.")
                } else {
                    Text(english ? "No recording is bundled. Practice offline with spoken lyrics, or open the credited recording online."
                                 : "Không kèm bản ghi. Ngoại tuyến có thể nghe giọng máy đọc lời; mở nguồn có ghi công để nghe bản gốc trực tuyến.")
                }
            }

            ForEach(song.lines.indices, id: \.self) { index in lyric(index).id(lineAnchor(index)) }
            if mode == 2 {
                Section {
                    Text((english ? "Correct: " : "Đã điền đúng: ") + "\(correct)/\(song.cloze.count)")
                        .accessibilityIdentifier("media.song.score")
                    Button(english ? "Try again" : "Làm lại") { answers = [:] }
                }
            }
            if mode == 0 {
                Section(english ? "Useful phrases" : "Cụm từ và cách dùng") {
                    ForEach(song.phrases.indices, id: \.self) { index in
                        let phrase = song.phrases[index]
                        VStack(alignment: .leading, spacing: 4) {
                            Text(phrase.en).font(.headline)
                            Text(phrase.vi).foregroundStyle(SpeaklyWeb.muted)
                        }
                        .textSelection(.enabled)
                        if review != nil {
                            Button {
                                session.stop()
                                let prefix = phrase.en.components(separatedBy: "...")[0]
                                    .trimmingCharacters(in: .whitespacesAndNewlines)
                                let example = song.lines.first { $0.en.localizedCaseInsensitiveContains(prefix) }?.en
                                cardDraft = ReviewCard(id: UUID().uuidString.lowercased(), front: phrase.en, back: phrase.vi,
                                                       example: example, source: (english ? "Song" : "Bài hát") + " · " + song.title)
                            } label: {
                                Label(english ? "Create flashcard" : "Tạo thẻ", systemImage: "plus.rectangle.on.rectangle")
                                    .accessibilityLabel((english ? "Create flashcard for " : "Tạo thẻ cho ") + phrase.en)
                            }
                            .accessibilityIdentifier("media.song.card.\(index)")
                        }
                    }
                    Text(english ? song.promptEN : song.promptVI)
                }
            }

            if let credit = song.credit, let original = song.source, let license = song.license {
                Section(english ? "Sources and rights" : "Nguồn và quyền sử dụng") {
                    Text(credit).font(.callout)
                    Link(english ? "Original recording" : "Bản thu gốc", destination: original)
                    Link(english ? "Licence" : "Giấy phép", destination: license)
                }
            }
        }
    }

    @ViewBuilder
    private func lyric(_ index: Int) -> some View {
        let line = song.lines[index]
        let number = String(index + 1)
        let id = song.id + "." + number
        let question = mode == 2 ? song.cloze.first { $0.lineIndex == index } : nil
        Section {
            if mode != 1 || revealed.contains(index) {
                if let question, answers[index] != question.answer {
                    Text(line.en.replacingOccurrences(of: question.answer, with: "_____")).font(.headline)
                } else {
                    Text(line.en).font(.headline)
                }
            }
            if translated { Text(line.vi).foregroundStyle(SpeaklyWeb.muted) }
            if mode == 1 {
                Button(revealed.contains(index) ? (english ? "Hide line " : "Ẩn lời dòng ") + number
                                               : (english ? "Reveal line " : "Hiện lời dòng ") + number) {
                    if revealed.contains(index) { revealed.remove(index) }
                    else { revealed.insert(index) }
                }
            }
            if let melody = song.melody {
                MediaPlay(session: session, id: id + ".tune", source: .melody(melody, line: index),
                          label: (english ? "Play melody, line " : "Nghe giai điệu dòng ") + number, english: english)
            }
            MediaPlay(session: session, id: id + ".read", source: .speak(line.en),
                      label: (english ? "Read line " : "Đọc dòng ") + number, english: english)
            if let question {
                ForEach(question.choices, id: \.self) { choice in
                    Button {
                        answers[index] = choice
                        announceResult(choice == question.answer ? (english ? "Correct." : "Đúng rồi!")
                                                                 : (english ? "Not quite. Try again." : "Chưa đúng. Thử lại nhé."))
                    } label: {
                        Label(choice, systemImage: answers[index] == choice ? "largecircle.fill.circle" : "circle")
                            .frame(minHeight: 44)
                    }
                    .disabled(answers[index] == question.answer)
                    .accessibilityAddTraits(answers[index] == choice ? .isSelected : [])
                }
                if let picked = answers[index] {
                    Text(picked == question.answer ? (english ? "Correct." : "Đúng rồi!")
                                                   : (english ? "Not quite. Try again." : "Chưa đúng. Thử lại nhé."))
                        .font(.callout.bold())
                }
            }
        } header: { Text((english ? "Line " : "Dòng ") + number) }
    }
}
#endif
