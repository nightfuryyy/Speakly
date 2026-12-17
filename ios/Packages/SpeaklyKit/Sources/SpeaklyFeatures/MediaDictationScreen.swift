#if os(iOS)
import Foundation
import SpeaklyCore
import SwiftUI

struct MediaDictationScreen: View {
    let library: MediaLibrary
    let session: MediaSession
    let english: Bool

    @State private var filter = "all"
    @State private var selectedID: String?
    @State private var answer = ""
    @State private var result: MediaDictation?
    @State private var revealed = false
    @State private var oversized = false
    @FocusState private var writing: Bool
    @Environment(\.scenePhase) private var phase

    private var lessons: [MediaLibrary.Dialogue] {
        if filter == "single" {
            return library.films.flatMap { film in
                film.cues.map { cue in
                    MediaLibrary.Dialogue(id: cue.id, filmID: film.id, title: film.title,
                                          start: cue.start, lines: [cue.text])
                }
            }
        }
        return library.dialogues.filter { filter == "all" || $0.filmID == filter }
    }

    private func retryLabel(_ id: String) -> String {
        if let index = library.dialogues.firstIndex(where: { $0.id == id }) {
            return (english ? "Dialogue " : "Hội thoại ") + String(index + 1)
                + " · " + library.dialogues[index].title
        }
        for film in library.films {
            if let index = film.cues.firstIndex(where: { $0.id == id }) {
                return film.title + (english ? " · Line " : " · Câu ") + String(index + 1)
            }
        }
        return english ? "Retry" : "Thử lại"
    }

    private func clear() {
        writing = false
        session.stop()
        result = nil
        answer = ""
        oversized = false
        revealed = false
    }

    private func show(_ id: String) {
        selectedID = id
        clear()
    }

    var body: some View {
        List {
            Section {
                Picker(english ? "Source" : "Nguồn", selection: Binding(
                    get: { filter },
                    set: { newValue in
                        guard newValue != filter else { return }
                        filter = newValue
                        selectedID = nil
                        clear()
                    }
                )) {
                    Text(english ? "All dialogues" : "Tất cả hội thoại").tag("all")
                    Text(english ? "Single lines" : "Từng câu").tag("single")
                    ForEach(library.films) { film in Text(film.title).tag(film.id) }
                }
                if !session.retryIDs.isEmpty {
                    DisclosureGroup((english ? "Retry this session: " : "Ôn lại trong phiên: ")
                                    + String(session.retryIDs.count)) {
                        ForEach(session.retryIDs, id: \.self) { id in
                            Button {
                                let mode = id.hasPrefix("dictation:") ? "all" : "single"
                                filter = mode
                                show(id)
                            } label: {
                                Label(retryLabel(id), systemImage: "arrow.counterclockwise")
                            }
                        }
                    }
                }
            }
            let items = lessons
            if let item = items.first(where: { $0.id == selectedID }) ?? items.first,
               let index = items.firstIndex(where: { $0.id == item.id }) {
                exercise(item, index: index, count: items.count)
                Section {
                    Button(english ? "Next exercise" : "Bài tiếp theo") {
                        show(items[(index + 1) % items.count].id)
                    }
                    .accessibilityIdentifier("media.dictation.next")
                    Button(english ? "Start over" : "Làm lại") { clear() }
                }
            }
        }
        .navigationTitle(english ? "Dictation" : "Nghe chép")
        .onDisappear { session.stop() }
        .onChange(of: phase) { _, state in if state != .active { session.stop() } }
    }

    @ViewBuilder
    private func exercise(_ item: MediaLibrary.Dialogue, index: Int, count: Int) -> some View {
        Section {
            Text(item.title).font(.title3.bold())
            MediaControls(session: session, english: english)
            MediaPlay(session: session, id: item.id, source: .speak(item.lines.joined(separator: "\n")),
                      label: english ? "Listen with device voice" : "Nghe bằng giọng máy", english: english)
            TextField(english ? "Type what you hear" : "Nhập lời bạn nghe được", text: $answer, axis: .vertical)
                .focused($writing).lineLimit(3...8)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .onChange(of: answer) { _, _ in result = nil; oversized = false }
                .accessibilityIdentifier("media.dictation.answer")
            Button(english ? "Check my answer" : "Kiểm tra") {
                writing = false
                do {
                    let checked = try MediaDictation.check(item.lines, answer: answer)
                    result = checked
                    if !revealed { session.mark(item.id, score: checked.score) }
                } catch {
                    oversized = true
                }
            }
            .disabled(answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityIdentifier("media.dictation.check")
            if oversized { Text(english ? "Shorten your answer." : "Hãy rút gọn câu trả lời.") }
            if let result {
                Text((english ? "Text match: " : "Độ khớp văn bản: ") + "\(result.score)%")
                    .font(.headline).accessibilityIdentifier("media.dictation.score")
                ForEach(result.corrections.indices, id: \.self) { index in
                    Text(feedback(result.corrections[index]))
                }
            }
            if !revealed && result == nil {
                Button(english ? "Show transcript" : "Xem lời") { revealed = true }
            } else {
                Text(item.lines.joined(separator: "\n")).textSelection(.enabled)
            }
        } header: { Text("\(index + 1)/\(count)") }
    }

    private func feedback(_ edit: MediaDictation.Edit) -> String {
        switch edit.kind {
        case .correct: return ""
        case .extra: return (english ? "Extra: " : "Thừa: ") + (edit.actual ?? "")
        case .missing: return (english ? "Missing: " : "Thiếu: ") + (edit.expected ?? "")
        case .wrong: return (edit.actual ?? "") + " → " + (edit.expected ?? "")
        }
    }
}
#endif
