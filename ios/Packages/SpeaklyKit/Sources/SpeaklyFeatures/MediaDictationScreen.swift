#if os(iOS)
import Combine
import Foundation
import SpeaklyCore
import SwiftUI

struct MediaDictationScreen: View {
    let library: MediaLibrary
    let session: MediaSession
    let english: Bool
    let review: ReviewModel?

    let mistakesOnly: Bool
    let savedRetryDestination: (@MainActor (MediaShelfPosition) -> AnyView)?
    let openSavedRetry: (@MainActor (MediaShelfPosition) -> Void)?
    @State private var privateDue: [MediaShelfHit] = []
    @State private var privateLoadFailed = false
    @State private var privateLoaded = false
    @State private var queuesLoaded = false
    @State private var privateLoadVersion = UUID()
    @State private var expanded = false
    @State private var filter = "all"
    @State private var selectedID: String?
    @State private var reviewFocus: [Int]?
    @State private var mastered = false
    @State private var answer = ""
    @State private var result: MediaDictation?
    @State private var revealed = false
    @State private var oversized = false
    @State private var cardDraft: ReviewCard?
    @State private var showingMissedWords = false
    @State private var hintOpen = false
    @FocusState private var writing: Bool
    @Environment(\.scenePhase) private var phase

    init(library: MediaLibrary, session: MediaSession, english: Bool, review: ReviewModel?,
         initialCueID: String? = nil, initialDialogueID: String? = nil, mistakesOnly: Bool = false,
         savedRetryDestination: (@MainActor (MediaShelfPosition) -> AnyView)? = nil,
         openSavedRetry: (@MainActor (MediaShelfPosition) -> Void)? = nil) {
        self.savedRetryDestination = savedRetryDestination; self.openSavedRetry = openSavedRetry
        self.mistakesOnly = mistakesOnly
        _expanded = State(initialValue: mistakesOnly)
        self.library = library; self.session = session; self.english = english; self.review = review
        if let cue = initialCueID, library.films.contains(where: { $0.cues.contains(where: { $0.id == cue }) }) {
            _filter = State(initialValue: "single")
            _selectedID = State(initialValue: cue)
        } else if let dialogue = initialDialogueID, library.dialogues.contains(where: { $0.id == dialogue }) {
            _selectedID = State(initialValue: dialogue)
        }
    }

    private var answerBinding: Binding<String> {
        Binding(get: { answer }, set: { next in
            result = nil
            showingMissedWords = false
            oversized = next.utf8.count > MediaDictation.maximumAnswerBytes
            // Reject a long paste without publishing its text or scoring a truncated prefix.
            if !oversized { answer = next }
        })
    }
    private var canCheck: Bool { result == nil && !oversized && MediaDictation.containsWords(answer) }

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
        showingMissedWords = false
        hintOpen = false
        oversized = false
        revealed = false
        reviewFocus = nil
        mastered = false
    }

    private func show(_ id: String) {
        selectedID = id
        clear()
    }

    var body: some View {
        List {
            Section {
                if !mistakesOnly {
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
                }
                let combined = session.dictation.retries.count + privateDue.count
                if mistakesOnly && queuesLoaded && (privateLoaded || (openSavedRetry == nil && savedRetryDestination == nil))
                    && combined == 0 && !session.historyFailed && !privateLoadFailed {
                    Text(english ? "No dictation mistakes are due." : "Không có lỗi nghe chép cần ôn.")
                }
                if privateLoadFailed {
                    Button(english ? "Could not read saved media mistakes. Retry" : "Chưa đọc được lỗi nguồn đã lưu. Thử lại") {
                        privateLoadVersion = UUID()
                    }
                }
                if combined > 0 {
                    DisclosureGroup((english ? "Review mistakes: " : "Ôn lỗi nghe chép: ")
                                    + String(combined), isExpanded: $expanded) {
                        ForEach(session.dictation.retries) { entry in
                            Button {
                                filter = entry.id.hasPrefix("dictation:") ? "all" : "single"
                                show(entry.id)
                                reviewFocus = entry.wordIndexes
                            } label: {
                                Label(retryLabel(entry.id), systemImage: "arrow.counterclockwise")
                            }
                            .accessibilityIdentifier("media.dictation.retry." + entry.id)
                        }
                        ForEach(privateDue) { entry in
                            let interval = entry.id.retryEnd.map { (english ? " · Scene, lines " : " · Cảnh, câu ")
                                + String(entry.id.line + 1) + "–" + String($0) }
                            let name = entry.title + (interval ?? ((english ? " · Line " : " · Câu ") + String(entry.id.line + 1)))
                            let identity = "media.dictation.retry.saved." + entry.id.sourceID.uuidString + "."
                                + String(entry.id.line) + "." + String(entry.id.retryEnd ?? -1)
                            if let savedRetryDestination {
                                NavigationLink {
                                    savedRetryDestination(entry.id)
                                } label: { Label(name, systemImage: "arrow.counterclockwise").privacySensitive() }
                                    .accessibilityIdentifier(identity)
                            } else if let openSavedRetry {
                                Button { openSavedRetry(entry.id) } label: {
                                    Label(name, systemImage: "arrow.counterclockwise").privacySensitive()
                                }
                                .accessibilityIdentifier(identity)
                            }
                        }
                    }
                    .accessibilityIdentifier("media.dictation.retry")
                }
            }
            let items = lessons
            if let item = items.first(where: { $0.id == selectedID }) ?? (mistakesOnly ? nil : items.first),
               let index = items.firstIndex(where: { $0.id == item.id }) {
                exercise(item, index: index, count: items.count)
                Section {
                    if !mistakesOnly {
                        Button(english ? "Next exercise" : "Bài tiếp theo") {
                            show(items[(index + 1) % items.count].id)
                        }
                        .accessibilityIdentifier("media.dictation.next")
                    }
                    Button(english ? "Start over" : "Làm lại") { clear() }
                }
            }
            history
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if writing {
                    let items = lessons
                    if let item = items.first(where: { $0.id == selectedID }) ?? (mistakesOnly ? nil : items.first) {
                        Button(session.playing == item.id ? (english ? "Stop" : "Dừng") : (english ? "Listen" : "Nghe")) {
                            session.toggle(item.id, .speak(item.lines.joined(separator: "\n")))
                        }.accessibilityIdentifier("media.dictation.keyboardListen")
                        Button(english ? "Hint" : "Gợi ý") { hintOpen = true; writing = false }
                        Spacer()
                        Button(english ? "Check" : "Chấm") { check(item) }.disabled(!canCheck)
                        Button(english ? "Done" : "Xong") { writing = false }
                    }
                }
            }
        }
        .navigationTitle(english ? "Dictation" : "Nghe chép")
        // Both Library routes can survive a backup restore in another tab.
        .task {
            await session.loadHistory(library: library)
            queuesLoaded = true
        }
        .task(id: privateLoadVersion) {
            guard savedRetryDestination != nil || openSavedRetry != nil else { return }
            do {
                let latest = try await MediaShelf.shared.due()
                try Task.checkCancellation()
                privateDue = latest; privateLoadFailed = false; privateLoaded = true
            } catch is CancellationError {} catch { privateLoadFailed = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: MediaShelf.didChange).receive(on: RunLoop.main)) { _ in
            privateLoadVersion = UUID()
        }
        .onDisappear { session.stop(); session.repeatSample = false }
        .onChange(of: phase) { _, state in if state != .active { session.stop() } }
        .sheet(item: $cardDraft) { draft in
            if let review { ReviewEditor(model: review, card: draft, english: english) }
        }
    }

    private var history: some View {
        Section(english ? "Recent dictation results" : "Kết quả nghe chép gần đây") {
            if session.historyFailed {
                Text(english ? "Could not read or save history. You can still practice."
                             : "Chưa đọc hoặc lưu được lịch sử. Bạn vẫn có thể luyện.")
                    .font(.callout).accessibilityIdentifier("media.dictation.historyError")
                Button(english ? "Reload history" : "Tải lại lịch sử") {
                    Task { await session.loadHistory(library: library) }
                }
                .disabled(session.historySaving)
            }
            if let average = session.dictation.average {
                let count = session.dictation.attempts.count
                let summary = count == 1 ? "1 attempt" : "\(count) attempts"
                Text(english ? "Average \(average)% · \(summary)" : "Trung bình \(average)% · \(count) lượt")
                    .font(.headline).accessibilityIdentifier("media.dictation.history")
                let recent = Array(session.dictation.attempts.prefix(5))
                ForEach(recent.indices, id: \.self) { index in
                    let attempt = recent[index]
                    Text("\(attempt.score)% · " + (attempt.dialogue
                        ? (english ? "Dialogue" : "Hội thoại")
                        : (english ? "Single line" : "Một câu")))
                }
            } else if !session.historyFailed {
                Text(english ? "Check an answer to start tracking results." : "Chấm bài đầu tiên để theo dõi kết quả.")
            }
        }
    }

    @ViewBuilder
    private func exercise(_ item: MediaLibrary.Dialogue, index: Int, count: Int) -> some View {
        Section {
            Text(item.title == "Public dialogue" && !english ? "Hội thoại công khai" : item.title).font(.title3.bold())
            PublicLessonSourceLabel(online: MediaLibrary.isPublic(item.id), english: english)
            if MediaLibrary.isPublic(item.id) {
                Text(english ? "This downloaded exercise is scored now. Its results are not added to saved review."
                             : "Bài đã tải được chấm trong lượt này, không thêm vào lịch ôn đã lưu.")
                    .font(.caption)
            }
            if reviewFocus != nil {
                Text(english ? "Reviewing a previous mistake" : "Đang ôn lại lỗi").font(.callout)
                if mastered {
                    Text(english ? "Correct on this retry." : "Bạn đã sửa đúng trong lượt này.")
                        .accessibilityIdentifier("media.dictation.mastered")
                }
            }
            DisclosureGroup(english ? "Fill-in hint" : "Gợi ý điền từ", isExpanded: $hintOpen) {
                let hints = MediaDictation.hint(item.lines, focusing: reviewFocus ?? [])
                ForEach(hints.indices, id: \.self) { index in
                    Text(verbatim: hints[index])
                }
            }
            .accessibilityIdentifier("media.dictation.hint")
            MediaControls(session: session, english: english)
            MediaPlay(session: session, id: item.id, source: .speak(item.lines.joined(separator: "\n")),
                      label: english ? "Listen with device voice" : "Nghe bằng giọng máy", english: english)
            Toggle(english ? "Repeat the sample" : "Lặp lại mẫu", isOn: Binding(
                get: { session.repeatSample },
                set: { value in session.stop(); session.repeatSample = value }
            ))
            .accessibilityIdentifier("media.dictation.repeat")
            TextField(english ? "Type what you hear" : "Nhập lời bạn nghe được", text: answerBinding, axis: .vertical)
                .focused($writing).lineLimit(3...8)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .accessibilityIdentifier("media.dictation.answer")
            Button(english ? "Check my answer" : "Kiểm tra") {
                check(item)
            }
            .disabled(!canCheck)
            .accessibilityIdentifier("media.dictation.check")
            if oversized {
                Text(english ? "Answer too long. Edit it or paste a shorter passage (up to 4,096 bytes)."
                             : "Câu trả lời quá dài. Hãy sửa hoặc dán đoạn ngắn hơn (tối đa 4.096 byte).")
                    .accessibilityIdentifier("media.dictation.tooLong")
            }
            if let result {
                Text((english ? "Text match: " : "Độ khớp văn bản: ") + "\(result.score)%")
                    .font(.headline).accessibilityIdentifier("media.dictation.score")
                ForEach(result.corrections.indices, id: \.self) { index in
                    Text(feedback(result.corrections[index]))
                }
                if review != nil, !revealed { missedWordCards(result, item: item) }
            }
            if !revealed && result == nil {
                Button(english ? "Show transcript" : "Xem lời") { revealed = true }
            } else {
                Text(item.lines.joined(separator: "\n")).textSelection(.enabled)
            }
        } header: { Text("\(index + 1)/\(count)") }
    }

    private func check(_ item: MediaLibrary.Dialogue) {
        guard canCheck else { return }
        writing = false
        do {
            let checked = try MediaDictation.check(item.lines, answer: answer)
            result = checked
            if !revealed {
                session.mark(item.id, result: checked)
                mastered = reviewFocus != nil && checked.corrections.isEmpty
            }
        } catch {
            oversized = true
        }
    }

    @ViewBuilder private func missedWordCards(_ result: MediaDictation, item: MediaLibrary.Dialogue) -> some View {
        let missed = missedWords(result)
        if !missed.isEmpty {
            Button {
                showingMissedWords.toggle()
            } label: {
                Label(english ? "Make flashcards from missed words" : "Tạo thẻ từ các từ nghe sai",
                      systemImage: showingMissedWords ? "chevron.up" : "chevron.down")
            }
            .accessibilityValue(showingMissedWords ? (english ? "Expanded" : "Đã mở") : (english ? "Collapsed" : "Đã thu"))
            .accessibilityIdentifier("media.dictation.missedCards")
            if showingMissedWords {
                ForEach(missed, id: \.self) { word in
                    Button {
                        session.stop()
                        let token = NSRegularExpression.escapedPattern(for: word)
                        let pattern = "(?i)(?<![\\p{L}\\p{N}'’‘ʼ])\(token)(?![\\p{L}\\p{N}'’‘ʼ])"
                        let example = item.lines.first {
                            $0.utf16.count <= 600 && $0.range(of: pattern, options: .regularExpression) != nil
                        }
                        cardDraft = ReviewCard(id: UUID().uuidString.lowercased(), front: word, back: "",
                                               example: example, source: english ? "Dictation" : "Nghe chép")
                    } label: {
                        Label(word, systemImage: "plus.rectangle.on.rectangle")
                            .accessibilityLabel((english ? "Create flashcard for " : "Tạo thẻ cho ") + word)
                    }
                    .accessibilityIdentifier("media.dictation.card." + word)
                }
            }
        }
    }

    private func missedWords(_ result: MediaDictation) -> [String] {
        var seen = Set<String>()
        return result.corrections.compactMap(\.expected).filter { word in
            word.utf16.count <= 400 && seen.insert(ReviewCard.comparable(word)).inserted
        }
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
