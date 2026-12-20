#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// This is a local shelf read, never exercise generation or a provider request.
struct SavedConversationShelf: View {
    let studio: any StudioShelf
    let english: Bool
    let onPractice: (@MainActor (String?) -> Void)?
    let makeAudio: @MainActor (LearningCard) -> any PracticeAudio
    @State private var rows: [StudioSavedExercise] = []
    @State private var loaded = false
    @State private var failed = false
    @State private var active: LearningDeck?
    @Environment(\.dismiss) private var dismiss
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }
    var body: some View {
        NavigationStack {
            SpeaklyList {
                if !loaded { ProgressView() }
                else if failed {
                    Text(t("Chưa đọc được kho. Bài có sẵn vẫn dùng được.", "Could not read this shelf. Bundled conversations still work."))
                    Button(t("Thử lại", "Retry")) { Task { await load() } }
                } else if rows.isEmpty {
                    Text(t("Chưa có tình huống đã lưu. Bạn vẫn có thể luyện bộ hỏi đáp có sẵn.", "No saved speaking scenarios yet. You can still use bundled questions."))
                }
                ForEach(rows) { row in
                    Button(english ? row.exercise.title.english : row.exercise.title.vietnamese) {
                        active = LearningDraft.savedConversation(row.exercise)
                    }
                }
            }.navigationTitle(t("Tình huống đã tạo", "Saved speaking scenarios"))
                .toolbar { Button(t("Đóng", "Close")) { dismiss() } }
                .sheet(item: $active) { deck in
                    LearningDraftSheet(kind: .roleplay, english: english, deck: deck, onPractice: onPractice, makeAudio: makeAudio)
                }
        }.task { await load() }
    }
    private func load() async {
        do {
            rows = try await studio.saved().filter { $0.exercise.mode == .speaking }
            failed = false
        } catch { failed = true }
        loaded = true
    }
}
#endif
