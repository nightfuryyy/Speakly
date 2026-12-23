import Foundation
import SpeaklyCore

/// The draft is ephemeral; only MediaDictationHistory's numeric projection leaves the screen.
nonisolated struct DictationTurn {
    enum InputIssue { case oversizedPaste, cannotCompare }

    private(set) var entryID = UUID()
    private(set) var answer = ""
    private(set) var result: MediaDictation?
    private(set) var inputIssue: InputIssue?

    var canCheck: Bool { result == nil && inputIssue == nil && MediaDictation.containsWords(answer) }

    mutating func receive(_ incoming: String, from entry: UUID) {
        // UIKit may write the previous input when a field resigns focus or is removed.
        // An old field cannot edit a newly selected exercise or invalidate a submitted result.
        guard entry == entryID, result == nil, incoming != answer else { return }
        guard incoming.utf8.count <= MediaDictation.maximumAnswerBytes else {
            inputIssue = .oversizedPaste
            return
        }
        answer = incoming
        inputIssue = nil
    }

    mutating func grade(_ reference: [String]) -> MediaDictation? {
        guard canCheck else { return nil }
        do {
            let checked = try MediaDictation.check(reference, answer: answer)
            result = checked
            return checked
        } catch {
            inputIssue = .cannotCompare
            return nil
        }
    }

    mutating func edit() {
        guard result != nil else { return }
        entryID = UUID()
        result = nil
        inputIssue = nil
    }
}

#if os(iOS)
import Combine
import SpeaklyDesign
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
    @State private var selectedSavedRetry: MediaShelfPosition?
    @State private var filter = "all"
    @State private var selectedID: String?
    @State private var reviewFocus: [Int]?
    @State private var mastered = false
    @State private var turn = DictationTurn()
    @State private var revealed = false
    @State private var gradedBeforeReveal = false
    @State private var correctionDetails = false
    @State private var cardDraft: ReviewCard?
    @State private var showingMissedWords = false
    @State private var hintOpen = false
    /// Remembered: a learner who prefers tapping should not switch on every line.
    @AppStorage("speakly.dictation.blanks") private var prefersBlanks = false
    /// Set for one line without changing the remembered choice.
    @State private var mustType = false
    private var blanks: Bool { prefersBlanks && !mustType }
    @State private var gapChoices: [Int: Int] = [:]
    /// Solving the gaps shows the line, so typing it afterwards is practice, not a graded attempt.
    @State private var solvedGaps = false
    @FocusState private var writing: Bool
    @Environment(\.scenePhase) private var phase

    init(library: MediaLibrary, session: MediaSession, english: Bool, review: ReviewModel?,
         initialCueID: String? = nil, initialDialogueID: String? = nil, mistakesOnly: Bool = false,
         savedRetryDestination: (@MainActor (MediaShelfPosition) -> AnyView)? = nil,
         openSavedRetry: (@MainActor (MediaShelfPosition) -> Void)? = nil) {
        self.savedRetryDestination = savedRetryDestination; self.openSavedRetry = openSavedRetry
        self.mistakesOnly = mistakesOnly
        self.library = library; self.session = session; self.english = english; self.review = review
        if let cue = initialCueID, library.films.contains(where: { $0.cues.contains(where: { $0.id == cue }) }) {
            _filter = State(initialValue: "single")
            _selectedID = State(initialValue: cue)
        } else if let dialogue = initialDialogueID, library.dialogues.contains(where: { $0.id == dialogue }) {
            _selectedID = State(initialValue: dialogue)
        }
    }

    private var answerBinding: Binding<String> {
        let entry = turn.entryID
        return Binding(get: { turn.answer }, set: { turn.receive($0, from: entry) })
    }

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
        turn = DictationTurn()
        writing = false
        session.stop()
        showingMissedWords = false
        correctionDetails = false
        hintOpen = false
        gapChoices = [:]
        solvedGaps = false
        revealed = false
        gradedBeforeReveal = false
        reviewFocus = nil
        mustType = false
        mastered = false
    }

    private func show(_ id: String) {
        selectedID = id
        clear()
    }

    var body: some View {
        SpeaklyList {
            if !mistakesOnly {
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
                }
            }
            retryQueue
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
                    // In gap mode "Clear gaps" does this without touching a typed answer kept behind it.
                    if !blanks || turn.result != nil {
                        Button(english ? "Start over" : "Làm lại") {
                            let typed = mustType
                            clear()
                            mustType = typed
                        }
                    }
                }
            } else {
                Section {
                    historySummary
                } header: { Text(english ? "Dictation history" : "Lịch sử nghe chép") }
            }
            recentAttempts
        }
        .navigationDestination(item: $selectedSavedRetry) { position in
            if let savedRetryDestination { savedRetryDestination(position) }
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
                        Button(english ? "Check" : "Chấm") { check(item) }
                            .disabled(!turn.canCheck)
                            .accessibilityIdentifier("media.dictation.keyboardCheck")
                        Button(english ? "Done" : "Xong") { writing = false }
                            .accessibilityIdentifier("media.dictation.keyboardDone")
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
        .guardsExit(when: turn.result == nil && (!turn.answer.isEmpty || (!gapChoices.isEmpty && !solvedGaps)))
        .onChange(of: phase) { _, state in if state != .active { session.stop() } }
        .sheet(item: $cardDraft) { draft in
            if let review { ReviewEditor(model: review, card: draft, english: english) }
        }
    }

    @ViewBuilder private var retryQueue: some View {
        let combined = session.dictation.retries.count + privateDue.count
        let ready = queuesLoaded && (privateLoaded || (openSavedRetry == nil && savedRetryDestination == nil))
        if combined > 0 || privateLoadFailed || mistakesOnly {
            Section {
                if privateLoadFailed {
                    Button(english ? "Could not read saved media mistakes. Retry" : "Chưa đọc được lỗi nguồn đã lưu. Thử lại") {
                        privateLoadVersion = UUID()
                    }
                }
                if combined > 0 {
                    let label = (english ? "Review mistakes: " : "Ôn lỗi nghe chép: ") + String(combined)
                    if mistakesOnly {
                        // A due shortcut opens a list of actual, independently accessible exercises.
                        Text(label).font(.headline).accessibilityIdentifier("media.dictation.retry")
                    } else {
                        Button {
                            expanded.toggle()
                        } label: {
                            Label(label, systemImage: expanded ? "chevron.up" : "chevron.down")
                        }
                        .accessibilityValue(expanded ? (english ? "Expanded" : "Đã mở") : (english ? "Collapsed" : "Đã thu"))
                        .accessibilityIdentifier("media.dictation.retry")
                    }
                    if mistakesOnly || expanded { retryRows }
                } else if mistakesOnly && !session.historyFailed && !privateLoadFailed {
                    if ready {
                        Text(english ? "No dictation mistakes are due." : "Không có lỗi nghe chép cần ôn.")
                            .accessibilityIdentifier("media.dictation.emptyDue")
                    } else {
                        ProgressView(english ? "Loading mistakes…" : "Đang tải lỗi cần ôn…")
                    }
                }
            }
        }
    }

    @ViewBuilder private var retryRows: some View {
        ForEach(session.dictation.retries) { entry in
            Button {
                filter = entry.id.hasPrefix("dictation:") ? "all" : "single"
                show(entry.id)
                reviewFocus = entry.wordIndexes
                mustType = true  // Only a typed line can clear a mistake.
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
            Button {
                if let openSavedRetry { openSavedRetry(entry.id) }
                else if savedRetryDestination != nil { selectedSavedRetry = entry.id }
            } label: {
                Label(name, systemImage: "arrow.counterclockwise").privacySensitive()
            }
            .accessibilityIdentifier(identity)
        }
    }

    @ViewBuilder private var historySummary: some View {
        if session.historyFailed {
            Text(english ? "Could not read or save history. You can still practice."
                         : "Chưa đọc hoặc lưu được lịch sử. Bạn vẫn có thể luyện.")
                .font(.callout).accessibilityIdentifier("media.dictation.historyError")
            Button(english ? "Reload history" : "Tải lại lịch sử") {
                Task { await session.loadHistory(library: library) }
            }
            .disabled(session.historySaving)
        }
        if session.historySaving {
            ProgressView(english ? "Saving attempt…" : "Đang lưu lượt chấm…")
        }
        if let average = session.dictation.average {
            let count = session.dictation.attempts.count
            let summary = count == 1 ? "1 attempt" : "\(count) attempts"
            Text(english ? "Average \(average)% · \(summary)" : "Trung bình \(average)% · \(count) lượt")
                .font(.callout).accessibilityIdentifier("media.dictation.history")
        } else if !session.historyFailed && !session.historySaving {
            Text(english ? "Check an answer to start tracking results." : "Chấm bài đầu tiên để theo dõi kết quả.")
                .font(.caption).foregroundStyle(SpeaklyWeb.muted)
        }
    }

    @ViewBuilder private var recentAttempts: some View {
        if !session.dictation.attempts.isEmpty {
            Section {
                DisclosureGroup(english ? "Recent dictation results" : "Kết quả nghe chép gần đây") {
                    let recent = Array(session.dictation.attempts.prefix(5))
                    ForEach(recent.indices, id: \.self) { index in
                        let attempt = recent[index]
                        Text("\(attempt.score)% · " + (attempt.dialogue
                            ? (english ? "Dialogue" : "Hội thoại")
                            : (english ? "Single line" : "Một câu")))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func exercise(_ item: MediaLibrary.Dialogue, index: Int, count: Int) -> some View {
        Section {
            Text(item.title == "Public dialogue" && !english ? "Hội thoại công khai" : item.title).font(SpeaklyWeb.readingFont)
            PublicLessonSourceLabel(online: MediaLibrary.isPublic(item.id), english: english)
            if MediaLibrary.isPublic(item.id) {
                Text(english ? "This downloaded exercise is scored now. Its results are not added to saved review."
                             : "Bài đã tải được chấm trong lượt này, không thêm vào lịch ôn đã lưu.")
                    .font(.caption)
            }
            if reviewFocus != nil {
                Text(english ? "Reviewing a previous mistake" : "Đang ôn lại lỗi").font(.callout)
            }
            let gaps = DictationBlanks(item.lines, focusing: reviewFocus ?? [])
            if gaps != nil && turn.result == nil {
                Picker(english ? "How to practise" : "Cách luyện", selection: Binding(
                    get: { blanks }, set: { mustType = false; prefersBlanks = $0 }
                )) {
                    Text(english ? "Type it all" : "Chép cả câu").tag(false)
                    Text(english ? "Fill the gaps" : "Điền từ").tag(true)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("media.dictation.mode")
                .onChange(of: blanks) { _, _ in writing = false }
            }
            let tapping = blanks && turn.result == nil
            if !tapping {
                DisclosureGroup(english ? "Fill-in hint" : "Gợi ý điền từ", isExpanded: $hintOpen) {
                    let hints = MediaDictation.hint(item.lines, focusing: reviewFocus ?? [])
                    ForEach(hints.indices, id: \.self) { index in
                        Text(verbatim: hints[index])
                    }
                }
                .accessibilityIdentifier("media.dictation.hint")
            }
            MediaControls(session: session, english: english)
            MediaPlay(session: session, id: item.id, source: .speak(item.lines.joined(separator: "\n")),
                      label: english ? "Listen with device voice" : "Nghe bằng giọng máy", english: english)
            Toggle(english ? "Repeat the sample" : "Lặp lại mẫu", isOn: Binding(
                get: { session.repeatSample },
                set: { value in session.stop(); session.repeatSample = value }
            ))
            .accessibilityIdentifier("media.dictation.repeat")
            if tapping, let gaps {
                DictationBlanksView(exercise: gaps, english: english, filled: $gapChoices)
                    .id(turn.entryID)
                    // The full line is readable as soon as every gap is right, checked or not.
                    .onChange(of: gapChoices) { _, filled in
                        if gaps.mistakes(filled).isEmpty { solvedGaps = true }
                    }
                    .padding(.vertical, 4)
            } else if let result = turn.result {
                Text(verbatim: turn.answer).lineLimit(3)
                    .foregroundStyle(SpeaklyWeb.muted).privacySensitive()
                Text((english ? "Text match: " : "Độ khớp văn bản: ") + "\(result.score)%")
                    .font(.headline).accessibilityIdentifier("media.dictation.score")
                if mastered {
                    Text(english ? "Correct on this retry." : "Bạn đã sửa đúng trong lượt này.")
                        .accessibilityIdentifier("media.dictation.mastered")
                }
                historySummary
                if review != nil, gradedBeforeReveal { missedWordCards(result, item: item) }
                Button(english ? "Edit my answer" : "Sửa câu trả lời") {
                    turn.edit()
                    gradedBeforeReveal = false
                    showingMissedWords = false
                    correctionDetails = false
                    mastered = false
                }
                .accessibilityIdentifier("media.dictation.editAnswer")
                if !result.corrections.isEmpty {
                    DisclosureGroup(english ? "Show corrections" : "Xem chi tiết lỗi", isExpanded: $correctionDetails) {
                        let corrections = result.corrections
                        ForEach(corrections.indices, id: \.self) { index in
                            Text(verbatim: DictationCorrections.text(corrections[index], english: english)).privacySensitive()
                        }
                    }
                    .accessibilityIdentifier("media.dictation.corrections")
                }
            } else {
                if solvedGaps {
                    Text(english ? "You have just seen this line, so typing it now is not graded. Start over to be graded."
                                 : "Bạn vừa xem cả câu khi điền từ, nên lần chép này không tính điểm. Bấm Làm lại để được chấm.")
                        .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                        .accessibilityIdentifier("media.dictation.ungraded")
                }
                TextField(english ? "Type what you hear" : "Nhập lời bạn nghe được", text: answerBinding, axis: .vertical)
                    .id(turn.entryID)
                    .focused($writing).lineLimit(3...8)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .privacySensitive()
                    .accessibilityIdentifier("media.dictation.answer")
                Button(english ? "Check my answer" : "Kiểm tra") { check(item) }
                    .disabled(!turn.canCheck)
                    .accessibilityIdentifier("media.dictation.check")
                if let issue = turn.inputIssue {
                    Text(inputIssue(issue)).accessibilityIdentifier("media.dictation.tooLong")
                }
                historySummary
            }

            if revealed {
                Text(item.lines.joined(separator: "\n")).textSelection(.enabled)
            } else {
                Button(english ? "Show transcript" : "Xem lời") { revealed = true; writing = false }
            }
        } header: { Text("\(index + 1)/\(count)") }
    }

    private func check(_ item: MediaLibrary.Dialogue) {
        guard let result = turn.grade(item.lines) else { return }
        // Commit before resigning focus; the outgoing field cannot roll back this turn.
        writing = false
        hintOpen = false
        session.stop()
        gradedBeforeReveal = !revealed && !solvedGaps
        announceResult((english ? "Text match: " : "Độ khớp văn bản: ") + "\(result.score)%")
        if gradedBeforeReveal {
            session.mark(item.id, result: result)
            mastered = reviewFocus != nil && result.corrections.isEmpty
        }
    }

    private func inputIssue(_ issue: DictationTurn.InputIssue) -> String {
        switch issue {
        case .oversizedPaste:
            return english ? "Answer too long. Edit it or paste a shorter passage (up to 4,096 bytes)."
                           : "Câu trả lời quá dài. Hãy sửa hoặc dán đoạn ngắn hơn (tối đa 4.096 byte)."
        case .cannotCompare:
            return english ? "This answer could not be compared. Shorten it or choose another passage."
                           : "Không đối chiếu được câu trả lời này. Hãy viết ngắn hơn hoặc chọn đoạn khác."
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
}
#endif
