#if os(iOS)
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

struct MediaFilmScreen: View {
    @Environment(ReviewModel.self) private var studyDays: ReviewModel?
    let film: MediaLibrary.Film
    let session: MediaSession
    let english: Bool
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("speakly.media.lastBundledFilm") private var recentFilm = ""
    @State private var selected = 0
    let library: MediaLibrary?
    let review: ReviewModel?
    @State private var card: ReviewCard?
    @State private var speaking = false
    @State private var wordRange: ClosedRange<Int>?
    @State private var showText = true
    @State private var showMeaning = true

    init(film: MediaLibrary.Film, session: MediaSession, english: Bool, initialLine: Int = 0,
         library: MediaLibrary? = nil, review: ReviewModel? = nil) {
        self.library = library; self.review = review
        self.film = film; self.session = session; self.english = english
        _selected = State(initialValue: film.cues.indices.contains(initialLine) ? initialLine : 0)
    }

    var body: some View {
        SpeaklyList {
            Section {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "film").foregroundStyle(SpeaklyWeb.accent).accessibilityHidden(true)
                    SpeaklyDisplay(film.title, style: .title2)
                }
                PublicLessonSourceLabel(online: MediaLibrary.isPublic(film.id), english: english)
                Picker(english ? "Line" : "Chọn câu", selection: $selected) {
                    ForEach(film.cues.indices, id: \.self) { index in
                        Text("\(index + 1) · " + clock(film.cues[index].start)).tag(index)
                    }
                }
                .accessibilityIdentifier("media.film.cue")
                .onChange(of: selected) { _, _ in session.stop(); wordRange = nil }
                .onChange(of: wordRange) { _, _ in session.stop() }
                cueActions
                Toggle(english ? "English transcript" : "Hiện phụ đề", isOn: $showText)
                Toggle(english ? "Vietnamese translation" : "Hiện bản dịch", isOn: $showMeaning)
                MediaControls(session: session, english: english)
            }
            if film.cues.indices.contains(selected) {
                let cue = film.cues[selected]
                Section {
                    if showText {
                        Text(cue.text).font(SpeaklyWeb.readingFont).lineSpacing(3)
                            .foregroundStyle(SpeaklyWeb.ink).textSelection(.enabled)
                            .padding(.vertical, 6)
                    }
                    if showMeaning { Text(cue.vi).foregroundStyle(SpeaklyWeb.bodyText) }
                    MediaPlay(session: session, id: cue.id, source: .speak(cue.text),
                              label: english ? "Read this line aloud" : "Nghe giọng máy đọc câu", english: english)
                    let phrase = MediaPhrase(cue.text, suggestion: cue.phrase)
                    let unit = phrase.text(in: wordRange).flatMap { $0 == cue.text ? nil : $0 } ?? ""
                    MediaPhrasePicker(phrase: phrase, english: english, selection: $wordRange)
                    if !unit.isEmpty {
                        MediaPlay(session: session, id: cue.id + ".phrase", source: .speak(unit),
                                  label: english ? "Listen to selection" : "Nghe phần đã chọn", english: english)
                    }
                    if let source = session.speakingSource {
                        Button(english ? "Speak and listen back" : "Nói theo và nghe lại") { session.stop(); speaking = true }
                            .sheet(isPresented: $speaking) {
                                MediaSpeakingTurn(text: unit.isEmpty ? cue.text : unit, english: english, source: source, progress: studyDays ?? review)
                            }
                    }
                    if let library = library ?? session.library {
                        NavigationLink {
                            MediaDictationScreen(library: library, session: session, english: english,
                                                 review: review, initialCueID: cue.id)
                        } label: { Label(english ? "Dictate this line" : "Nghe chép câu này", systemImage: "text.cursor") }
                        .accessibilityIdentifier("media.film.dictate")
                    }
                    if review != nil && !MediaLibrary.isPublic(film.id) {
                        Button(english ? "Make a flashcard" : "Tạo thẻ từ câu này") {
                            session.stop()
                            card = ReviewCard(id: UUID().uuidString.lowercased(), front: unit.isEmpty ? cue.text : unit,
                                              back: unit.isEmpty ? cue.vi : "", example: cue.text,
                                              source: MediaCardOrigin.film(cue.id).encoded)
                        }
                    }
                } header: {
                    Text(clock(cue.start) + " – " + clock(cue.end))
                } footer: {
                    Text(english ? "Time in the original film. An installed US voice reads the line."
                                 : "Mốc thời gian trong phim gốc. Bài dùng giọng Anh–Mỹ trên máy.")
                }
            }
            Section(english ? "Film source" : "Nguồn phim") {
                Text(film.credit).font(.callout).textSelection(.enabled)
                Link(english ? "Open source website" : "Mở trang nguồn", destination: film.source)
                if let license = film.license, let name = film.licenseName {
                    Link((english ? "License: " : "Giấy phép: ") + name, destination: license)
                }
            }
        }
        .navigationTitle(english ? "Film lines" : "Theo phim")
        .sheet(item: $card) { draft in
            if let review { ReviewEditor(model: review, card: draft, english: english) }
        }
        .onAppear { if !MediaLibrary.isPublic(film.id), recentFilm != film.id { recentFilm = film.id } }
        .onDisappear { session.stop() }
        .onChange(of: phase) { _, state in if state != .active { session.stop() } }
    }

    private var cueActions: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                                                   : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button {
                if selected > 0 { selected -= 1 }
            } label: {
                Label(english ? "Previous line" : "Câu trước", systemImage: "chevron.backward")
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("media.film.previous")
            .disabled(selected == 0)
            Button {
                if selected + 1 < film.cues.count { selected += 1 }
            } label: {
                Label(english ? "Next line" : "Câu tiếp theo", systemImage: "chevron.forward")
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("media.film.next")
            .disabled(selected + 1 >= film.cues.count)
        }
        // Separate buttons inside a List row must not inherit row-wide activation.
        .buttonStyle(SpeaklySecondaryButtonStyle())
    }

    private func clock(_ value: Double) -> String {
        guard value.isFinite, value >= 0, value < 86_400 else { return "--:--" }
        let seconds = Int(value)
        return "\(seconds / 60):" + (seconds % 60 < 10 ? "0" : "") + "\(seconds % 60)"
    }
}
#endif
