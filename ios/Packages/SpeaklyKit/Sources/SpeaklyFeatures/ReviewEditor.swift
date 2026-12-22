#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

struct ReviewProblem: View {
    let issue: ReviewDataError
    let english: Bool
    var body: some View {
        switch issue {
        case .duplicateCard:
            Text(english ? "A card with this content already exists." : "Đã có thẻ trùng nội dung.")
        case .staleRevision:
            Text(english ? "The collection changed. Check the new version first."
                 : "Kho thẻ đã thay đổi. Hãy kiểm tra lại trước khi sửa.")
        case .recoveryRequired:
            Text(english ? "The earlier snapshot is read-only. Restore a study backup before editing."
                 : "Bản lưu trước chỉ đọc. Hãy khôi phục từ bản sao lưu dữ liệu học trước khi chỉnh sửa.")
        default:
            Text(english ? "Couldn’t read or save the data. Try again. (REVIEW_DATA)"
                 : "Chưa đọc hoặc lưu được dữ liệu. Hãy thử lại. (REVIEW_DATA)")
        }
    }
}

/// Hold the displayed card identity through confirmation. A stale or failed
/// write cannot close the sheet as if the card had been removed successfully.
struct ReviewDeleteConfirmation: View {
    let model: ReviewModel
    let card: ReviewCard
    let english: Bool
    @Environment(\.dismiss) private var dismiss

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }
    private var unchanged: Bool { model.page?.deck.cards.contains(card) == true }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(card.front).font(.headline).privacySensitive()
                            .accessibilityIdentifier("review.collection.deleteTarget")
                        Text(t("Thẻ và lịch ôn của thẻ sẽ bị xóa khỏi thiết bị này.",
                               "This removes the card and its review schedule from this device."))
                        if !unchanged {
                            Text(t("Thẻ đã thay đổi. Đóng và kiểm tra lại trước khi xóa.",
                                   "The card changed. Close this sheet and check it before deleting."))
                        }
                        if let issue = model.issue { ReviewProblem(issue: issue, english: english) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
                }
                .speaklyStudyPage()
                Button(role: .destructive) {
                    guard unchanged, model.canEdit else { return }
                    model.change(.delete(card.id)) { dismiss() }
                } label: {
                    Text(t("Xóa thẻ", "Delete card")).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent).tint(.red)
                .disabled(!unchanged || !model.canEdit)
                .accessibilityIdentifier("review.collection.confirmDelete")
                if model.saving { ProgressView() }
            }
            .padding(16)
            .navigationTitle(t("Xóa thẻ ôn", "Delete flashcard"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(t("Giữ thẻ", "Keep card")) { dismiss() }
                        .disabled(model.saving)
                        .accessibilityIdentifier("review.collection.keepCard")
                }
            }
        }
        .interactiveDismissDisabled(model.saving)
    }
}

public struct ReviewEditor: View {
    let model: ReviewModel
    let card: ReviewCard
    let english: Bool
    @State private var front: String
    @State private var back: String
    @State private var example: String
    @Environment(\.dismiss) private var dismiss

    public init(model: ReviewModel, card: ReviewCard, english: Bool) {
        self.model = model
        self.card = card
        self.english = english
        _front = State(initialValue: card.front)
        _back = State(initialValue: card.back)
        _example = State(initialValue: card.example ?? "")
    }

    private var edited: Bool {
        front != card.front || back != card.back || example != (card.example ?? "")
    }

    private var invalid: Bool {
        [front, back].contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.utf16.count > 400 }
            || example.utf16.count > 600
    }

    public var body: some View {
        NavigationStack {
            SpeaklyForm {
                Section {
                    TextField(english ? "Front" : "Mặt trước", text: $front, axis: .vertical)
                        .accessibilityIdentifier("card.front")
                    TextField(english ? "Back" : "Mặt sau", text: $back, axis: .vertical)
                        .accessibilityIdentifier("card.back")
                    TextField(english ? "Example" : "Ví dụ", text: $example, axis: .vertical)
                        .accessibilityIdentifier("card.example")
                } footer: {
                    Text(english ? "400 characters per side. Up to 600 for the example."
                         : "Mỗi mặt tối đa 400 ký tự. Ví dụ tối đa 600 ký tự.")
                }
                if model.page?.recovered == true {
                    ReviewProblem(issue: .recoveryRequired, english: english)
                } else if let issue = model.issue {
                    ReviewProblem(issue: issue, english: english)
                    if model.page == nil {
                        Button(english ? "Reload collection" : "Tải lại kho thẻ") { model.refresh() }
                            .disabled(model.saving)
                    }
                } else if model.page == nil {
                    ProgressView(english ? "Opening collection…" : "Đang mở kho thẻ…")
                }
            }
            .navigationTitle(english ? "Flashcard" : "Thẻ từ")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(english ? "Cancel" : "Hủy") { dismiss() }.disabled(model.saving)
                        .accessibilityIdentifier("card.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(english ? "Save" : "Lưu") {
                        let item = ReviewCard(id: card.id, front: front, back: back, example: example, source: card.source)
                        model.change(.upsert(item)) { dismiss() }
                    }
                    .accessibilityIdentifier("card.save")
                    .disabled(invalid || !model.canEdit)
                }
            }
        }
        .interactiveDismissDisabled(model.saving || edited)
        .task {
            if model.issue == .duplicateCard { model.clearIssue() }
            if model.page == nil, !model.saving { model.refresh() }
        }
    }
}
#endif
