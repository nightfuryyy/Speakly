#if os(iOS)
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

struct StudyDocumentPractice: View {
    let items: [StudyLesson]
    let initial: Int
    let english: Bool
    let makeAudio: @MainActor (LearningCard, Data?) -> any PracticeAudio
    let complete: (String) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var position: Int?
    @State private var finished = Set<String>()
    @State private var mode = StudyMode.shadow
    @State private var busy = false
    @State private var failed = false
    @State private var playing = false
    @State private var exit = StudyExitGuard()
    @State private var confirmExit = false

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        NavigationStack {
            Group {
                if items.indices.contains(position ?? initial), finished.count < items.count {
                    practice(items[position ?? initial])
                } else {
                    ViewThatFits(in: .vertical) {
                        completion.fixedSize(horizontal: false, vertical: true)
                        ScrollView { completion }
                    }
                    .speaklyStatePage()
                }
            }
            .navigationTitle(t("Tài liệu của tôi", "My documents"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(t("Đóng", "Close")) {
                        if exit.hasUnsavedWork { confirmExit = true } else { dismiss() }
                    }
                        .disabled(busy)
                        .accessibilityIdentifier("documents.practice.close")
                }
            }
        }
        .modifier(SheetExitPrompt(exit: exit, english: english, blocked: busy, asking: $confirmExit) { dismiss() })
    }

    private var completion: some View {
        VStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.largeTitle).foregroundStyle(SpeaklyWeb.emerald).accessibilityHidden(true)
            SpeaklyDisplay(t("Đã xong lượt học", "Practice complete"), style: .title2)
                .accessibilityIdentifier("documents.practice.completed")
        }
        .multilineTextAlignment(.center)
        .speaklyStudyCard(alignment: .center)
        .frame(maxWidth: 560)
        .padding(18)
        .frame(maxWidth: .infinity)
    }

    private func practice(_ item: StudyLesson) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SpeaklyDisplay(item.title, style: .title2)
                Text("\((position ?? initial) + 1)/\(items.count) · \(item.level) · \(item.category)")
                    .font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
                    .accessibilityIdentifier("documents.practice.position")
                Picker(t("Cách luyện", "Mode"), selection: $mode) {
                    Text("Shadowing").tag(StudyMode.shadow)
                    Text(t("Tự trả lời", "Your answer")).tag(StudyMode.answer)
                    if item.mp3 != nil { Text(t("Nghe chép", "Dictation")).tag(StudyMode.dictation) }
                }
                .pickerStyle(.menu).disabled(playing)
                .accessibilityIdentifier("documents.mode")
                StudyDocumentTurn(item: item, mode: mode, english: english, makeAudio: makeAudio,
                                  playing: $playing, switchMode: { mode = $0 }, mark: { finish(item) })
                    .id(mode)
                if failed {
                    Label(t("Chưa thể lưu tiến độ. Hãy thử lại.", "Could not save progress. Try again."),
                          systemImage: "exclamationmark.triangle")
                        .accessibilityIdentifier("documents.practice.saveError")
                }
                if busy { ProgressView() }
                if items.count > 1 {
                    Button(t("Bỏ qua", "Skip")) { move() }.buttonStyle(SpeaklyLinkButtonStyle()).disabled(playing)
                }
            }
            .padding(18)
            .frame(maxWidth: 600, alignment: .leading).frame(maxWidth: .infinity)
            .disabled(busy)
        }
        .speaklyStudyPage()
        .id(item.id)
        .scrollDismissesKeyboard(.interactively)
    }

    private func move() {
        let start = position ?? initial
        guard !items.isEmpty else { return }
        for step in 1...items.count {
            let candidate = (start + step) % items.count
            if !finished.contains(items[candidate].id) {
                position = candidate
                failed = false
                mode = .shadow
                break
            }
        }
    }

    private func finish(_ item: StudyLesson) {
        guard !busy, !playing else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                try await complete(item.id)
                finished.insert(item.id)
                move()
            } catch { failed = true }
        }
    }
}

private struct StudyDocumentTurn: View {
    let item: StudyLesson
    let mode: StudyMode
    let english: Bool
    let makeAudio: @MainActor (LearningCard, Data?) -> any PracticeAudio
    @Binding var playing: Bool
    let switchMode: (StudyMode) -> Void
    let mark: () -> Void
    @Environment(\.scenePhase) private var scenePhase
    @Environment(ReviewModel.self) private var studyDays: ReviewModel?
    @FocusState private var focused: Bool
    @State private var player: PracticeModel?
    @State private var draft = ""
    @State private var result: MediaDictation?
    @State private var oversized = false

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }
    private var idle: Bool { player?.mode == .idle }
    private var supplied: Bool { !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    /// Shadowing a line is throwaway practice. An answer, or a transcript not checked yet, is not.
    private var unsaved: Bool {
        if supplied && result == nil { return true }
        guard let player else { return false }
        return player.mode == .recording || player.mode == .processing || player.localFeedback.edited
            || (mode == .answer && player.hasTake)
    }
    private var sample: Data? { mode == .answer ? nil : item.mp3 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if mode != .dictation {
                VStack(alignment: .leading, spacing: 10) {
                    Text(mode == .answer ? item.question : item.text)
                        .font(SpeaklyWeb.readingFont).foregroundStyle(SpeaklyWeb.ink).lineSpacing(3)
                        .accessibilityIdentifier("documents.prompt")
                    Label(item.tip, systemImage: "lightbulb").font(.callout).foregroundStyle(SpeaklyWeb.bodyText)
                    Text(item.phrase + " · " + item.meaning)
                    if !item.source.isEmpty { Text(item.source).font(.caption).foregroundStyle(SpeaklyWeb.muted) }
                }
                .speaklyStudyCard()
            }
            if let player {
                LearningControls(model: player, english: english, canRecord: mode != .dictation,
                                 deviceVoice: sample == nil,
                                 feedbackPrompt: mode == .shadow ? .reference(item.text) : .freeResponse)
            }
            if mode != .shadow {
                TextField(mode == .dictation ? t("Gõ những gì bạn nghe được", "Type what you hear")
                                              : t("Gõ hoặc ghi âm câu trả lời", "Type or record your answer"),
                          text: $draft, axis: .vertical)
                    .focused($focused).autocorrectionDisabled().textInputAutocapitalization(.never)
                    .speaklyInput().lineLimit(2...8)
                    .accessibilityIdentifier("documents.practice.input")
                    .onChange(of: draft) { _, new in
                        result = nil
                        oversized = false
                        if new.utf16.count > 2_200 { draft = InterviewProfile.clip(new, 2_200) }
                    }
            }
            switch mode {
            case .shadow:
                Button(t("Luyện trả lời", "Try your own answer")) { switchMode(.answer) }
                    .buttonStyle(SpeaklyPrimaryButtonStyle()).controlSize(.large).disabled(!idle)
                    .accessibilityIdentifier("documents.practice.tryAnswer")
            case .answer:
                Button(t("Hoàn tất bài", "Complete lesson")) {
                    focused = false
                    mark()
                }
                .buttonStyle(SpeaklyPrimaryButtonStyle()).controlSize(.large)
                .disabled(!idle || !(supplied || player?.hasTake == true))
                .accessibilityIdentifier("documents.practice.complete")
            case .dictation:
                dictation
            }
            Text(t("Bản ghi và câu đã gõ sẽ mất khi bạn chuyển bài hoặc đổi cách luyện.",
                   "Changing lessons or modes discards this recording and typed reply."))
                .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
        }
        .task {
            guard player == nil else { return }
            let card = item.card(mode)
            let days = studyDays
            let practice = PracticeModel(store: LearningPromptStore(card: card), audio: makeAudio(card, sample),
                                         onCompletedTurn: { _ in days?.change(.practice(nil, SpeakingStats.localDay(Date()))) })
            player = practice
            await practice.load()
        }
        .onChange(of: player?.mode) { _, next in playing = next != nil && next != .idle }
        .onChange(of: scenePhase) { _, state in
            if state == .background { player?.suspend() }
        }
        .onDisappear { player?.interrupt(); player = nil; playing = false; draft = "" }
        .guardsExit(when: unsaved, blockingSwipe: supplied || playing || player?.hasTake == true)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(t("Xong", "Done")) { focused = false }
                    .accessibilityIdentifier("documents.practice.keyboardDone")
            }
        }
    }

    @ViewBuilder private var dictation: some View {
        Button(t("Kiểm tra bản chép", "Check dictation")) {
            focused = false
            do {
                let graded = try MediaDictation.check([item.text], answer: draft)
                result = graded
                announceResult(t("Bản chép khớp ", "Dictation match ") + "\(graded.score)%")
            }
            catch { oversized = true }
        }
        .buttonStyle(SpeaklyPrimaryButtonStyle()).controlSize(.large).disabled(!idle || !supplied)
        if oversized {
            Text(t("Đoạn này vượt giới hạn so sánh tự động. Hãy tự đối chiếu với câu mẫu.",
                   "This exceeds the automatic comparison limit. Compare with the reference instead."))
        }
        if let result {
            Text(t("Bản chép khớp ", "Dictation match ") + "\(result.score)%")
                .font(.headline).accessibilityIdentifier("documents.score")
            ForEach(Array(result.corrections.prefix(25).enumerated()), id: \.offset) { pair in
                let edit = pair.element
                Text((edit.actual ?? t("Thiếu", "Missing")) + " → " + (edit.expected ?? t("Thừa", "Extra")))
            }
            if result.corrections.count > 25 {
                Text(t("Hiển thị 25 chỗ đầu tiên cần sửa.", "Showing the first 25 corrections."))
            }
        }
        if oversized || result != nil {
            Text(item.text)
            Button(t("Luyện nói đoạn này", "Shadow this passage")) { switchMode(.shadow) }
                .controlSize(.large).buttonStyle(SpeaklySecondaryButtonStyle()).disabled(!idle)
        }
    }
}
#endif
