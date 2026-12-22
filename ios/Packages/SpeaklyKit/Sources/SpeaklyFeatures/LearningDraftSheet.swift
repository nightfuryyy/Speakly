#if os(iOS)
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

struct LearningDraftSheet: View {
    let kind: LearningKind
    let english: Bool
    @State private var shelf: LearningShelf
    @State private var active: LearningDeck?
    @State private var passage = ""
    @State private var role = ""
    @State private var goal = ""
    @State private var opening = ""
    @State private var exit = StudyExitGuard()
    @State private var confirmExit = false
    @Environment(\.dismiss) private var dismiss

    init(kind: LearningKind, english: Bool, deck: LearningDeck? = nil,
         onPractice: (@MainActor (String?) -> Void)? = nil,
         makeAudio: @escaping @MainActor (LearningCard) -> any PracticeAudio) {
        self.kind = kind
        self.english = english
        let studyDay: (@MainActor (String?) -> Void)?
        if let onPractice { studyDay = { _ in onPractice(nil) } } else { studyDay = nil }
        _shelf = State(initialValue: LearningShelf(store: LearningDraftStore(), onPractice: studyDay, makeAudio: makeAudio))
        _active = State(initialValue: deck)
    }

    private func text(_ vi: String, _ en: String) -> String { english ? en : vi }
    private var missing: Bool {
        let fields = kind == .reading ? [passage] : [goal, role, opening]
        return fields.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// Close is explicit and the footer says what it discards; a stray swipe is neither.
    private var hasInput: Bool {
        [passage, goal, role, opening].contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let active {
                    LearningSession(shelf: shelf, deck: active, english: english,
                                    isSaved: { _ in false }, bookmark: { _ in })
                } else {
                    editor
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(text("Đóng", "Close")) {
                        if exit.hasUnsavedWork { confirmExit = true } else { dismiss() }
                    }
                        .accessibilityIdentifier("library.draft.close")
                }
            }
        }
        .modifier(SheetExitPrompt(exit: exit, english: english, blocked: hasInput, asking: $confirmExit) { dismiss() })
    }

    private var editor: some View {
        SpeaklyForm {
            Section {
                if kind == .reading {
                    field(text("Dán đoạn văn tiếng Anh", "Paste a passage in English"), $passage, 1_300,
                          id: "library.draft.passage")
                    Text(text("Đọc cả đoạn trước, sau đó luyện từng câu.",
                              "Read the passage first, then practise each sentence."))
                } else {
                    field(text("Mục tiêu của bạn", "Your goal"), $goal, 240,
                          id: "library.draft.goal")
                    field(text("Vai của người đối thoại", "Other speaker’s role"), $role, 160,
                          id: "library.draft.role")
                    field(text("Câu mở đầu của họ (tiếng Anh)", "Their opening line in English"), $opening, 240,
                          id: "library.draft.opening")
                    Text(text("Những câu hỏi sau là gợi ý có sẵn, không phải phản hồi AI.",
                              "Follow-up questions are scripted, not AI responses."))
                }
            } footer: {
                Text(text("Chỉ dùng trong phiên này. Đóng cửa sổ sẽ bỏ nội dung bạn đã nhập.",
                          "For this session only. Closing the sheet discards your input."))
            }
            Button(text("Bắt đầu luyện", "Start practising")) {
                active = kind == .reading ? LearningDraft.reading(passage)
                    : LearningDraft.roleplay(goal: goal, role: role, opening: opening)
            }
            .disabled(missing)
            .accessibilityIdentifier("library.draft.start")
        }
        .navigationTitle(kind == .reading ? text("Tự nhập đoạn đọc", "Your passage")
                                          : text("Tạo tình huống", "Create a roleplay"))
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.immediately)
    }

    @ViewBuilder private func field(_ label: String, _ value: Binding<String>, _ limit: Int,
                                    id: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField(label, text: value, axis: .vertical)
                .lineLimit(2...7).autocorrectionDisabled()
                .accessibilityLabel(label)
                .accessibilityIdentifier(id)
                .onChange(of: value.wrappedValue) { _, new in
                    if new.utf16.count > limit { value.wrappedValue = LearningDraft.limit(new, to: limit) }
                }
            Text("\(value.wrappedValue.utf16.count)/\(limit)").font(.caption).foregroundStyle(SpeaklyWeb.muted)
        }
    }
}
#endif
