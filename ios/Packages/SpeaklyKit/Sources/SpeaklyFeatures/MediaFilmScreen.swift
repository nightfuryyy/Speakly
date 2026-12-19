#if os(iOS)
import SpeaklyCore
import SwiftUI

struct MediaFilmScreen: View {
    let film: MediaLibrary.Film
    let session: MediaSession
    let english: Bool
    @Environment(\.scenePhase) private var phase
    @State private var selected = 0
    @State private var showText = true
    @State private var showMeaning = true

    init(film: MediaLibrary.Film, session: MediaSession, english: Bool, initialLine: Int = 0) {
        self.film = film; self.session = session; self.english = english
        _selected = State(initialValue: film.cues.indices.contains(initialLine) ? initialLine : 0)
    }

    var body: some View {
        List {
            Section {
                Text(film.title).font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Picker(english ? "Line" : "Chọn câu", selection: $selected) {
                    ForEach(film.cues.indices, id: \.self) { index in
                        Text("\(index + 1) · " + clock(film.cues[index].start)).tag(index)
                    }
                }
                .accessibilityIdentifier("media.film.cue")
                .onChange(of: selected) { _, _ in session.stop() }
                Toggle(english ? "English transcript" : "Hiện phụ đề", isOn: $showText)
                Toggle(english ? "Vietnamese translation" : "Hiện bản dịch", isOn: $showMeaning)
                MediaControls(session: session, english: english)
            }
            if film.cues.indices.contains(selected) {
                let cue = film.cues[selected]
                Section {
                    if showText { Text(cue.text).font(.title3.bold()).textSelection(.enabled) }
                    if showMeaning { Text(cue.vi).foregroundStyle(.secondary) }
                    MediaPlay(session: session, id: cue.id, source: .speak(cue.text),
                              label: english ? "Read this line aloud" : "Nghe giọng máy đọc câu", english: english)
                    Button(english ? "Previous line" : "Câu trước") {
                        if selected > 0 { selected -= 1 }
                    }
                    .disabled(selected == 0)
                    Button(english ? "Next line" : "Câu tiếp theo") {
                        if selected + 1 < film.cues.count { selected += 1 }
                    }
                    .disabled(selected + 1 >= film.cues.count)
                    .accessibilityIdentifier("media.film.next")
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
            }
        }
        .navigationTitle(english ? "Film lines" : "Theo phim")
        .onDisappear { session.stop() }
        .onChange(of: phase) { _, state in if state != .active { session.stop() } }
    }

    private func clock(_ value: Double) -> String {
        guard value.isFinite, value >= 0, value < 86_400 else { return "--:--" }
        let seconds = Int(value)
        return "\(seconds / 60):" + (seconds % 60 < 10 ? "0" : "") + "\(seconds % 60)"
    }
}
#endif
