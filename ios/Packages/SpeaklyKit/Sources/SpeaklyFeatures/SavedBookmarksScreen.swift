#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// The Today shortcut shows bookmarks, not the separate recall workspace.
/// Selecting a known row sends its exact stable sentence ID back to Today.
public struct SavedBookmarksScreen: View {
    private let model: ReviewModel
    private let english: Bool
    private let openSentence: @MainActor (String) -> Void

    public init(model: ReviewModel, english: Bool, openSentence: @escaping @MainActor (String) -> Void) {
        self.model = model
        self.english = english
        self.openSentence = openSentence
    }

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    public var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                if model.issue != nil {
                    Text(t("Chưa đọc được các câu đã lưu.", "Could not load saved sentences."))
                    Button(t("Tải lại", "Reload")) { model.refresh() }.buttonStyle(SpeaklySecondaryButtonStyle())
                }
                if let page = model.page {
                    if page.recovered { recoveryNotice }
                    let unresolved = Set(page.stars).count - page.sentences.count
                    if unresolved > 0 {
                        Text(t("\(unresolved) câu đã lưu thuộc các bài chưa có trên thiết bị.",
                               "\(unresolved) saved sentences belong to lessons not available on this device."))
                            .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                    }
                    if page.stars.isEmpty {
                        VStack(spacing: 8) {
                            Image(systemName: "bookmark").font(.title2).foregroundStyle(SpeaklyWeb.accentDark)
                                .accessibilityHidden(true)
                            Text(t("Chưa có câu nào được lưu.", "No saved sentences yet.")).font(.headline)
                            Text(t("Nhấn “Lưu câu” để ôn lại những câu bạn thích.",
                                   "Save a sentence to keep it for later."))
                                .font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
                        }
                        .padding(16).frame(maxWidth: .infinity, minHeight: 144)
                        .multilineTextAlignment(.center).speaklyPanel()
                        .accessibilityIdentifier("bookmarks.empty")
                    }
                    ForEach(page.sentences) { bookmark($0) }
                } else if model.issue == nil {
                    ProgressView()
                }
            }
            .padding(14).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .foregroundStyle(SpeaklyWeb.ink).speaklyPage()
        .navigationTitle(t("Câu đã lưu", "Saved sentences")).navigationBarTitleDisplayMode(.inline)
        .task { if model.page == nil, !model.saving { model.refresh() } }
    }

    private var recoveryNotice: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(t("Đang hiển thị bản lưu trước", "Showing an earlier snapshot"),
                  systemImage: "exclamationmark.triangle")
                .font(.headline)
            Text(t("Không đọc được bản lưu mới nhất. Bạn vẫn có thể mở câu và sao lưu, nhưng chưa thể bỏ lưu cho đến khi khôi phục dữ liệu.",
                   "The latest snapshot couldn’t be read. You can open sentences and export a backup, but removing bookmarks is unavailable until you restore your data."))
                .font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
                .accessibilityIdentifier("bookmarks.recovery.notice")
            NavigationLink(value: ReviewRoute.transfer) {
                Label(t("Sao lưu và khôi phục", "Backup and restore"), systemImage: "arrow.up.arrow.down")
            }
            .buttonStyle(SpeaklySecondaryButtonStyle())
            .accessibilityIdentifier("bookmarks.recovery.backup")
            .disabled(model.saving)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).speaklyPanel()
    }

    private var canRemoveBookmark: Bool {
        model.canEdit
    }

    private func bookmark(_ card: ReviewCard) -> some View {
        let topic = HomeTopicText.label(card.source ?? "", english: english)
        let line = card.id.split(separator: "-").last.flatMap { Int($0) }.map { $0 + 1 }
        return HStack(alignment: .center, spacing: 8) {
            Button { openSentence(card.id) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(card.front).font(.headline)
                    if let line {
                        Text(t("\(topic) · Câu \(line)", "\(topic) · Line \(line)"))
                            .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("bookmarks.open." + card.id)
            Button {
                guard canRemoveBookmark else { return }
                model.change(.toggle(card.id))
            } label: {
                Image(systemName: "bookmark.fill").foregroundStyle(SpeaklyWeb.accentDark)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(t("Bỏ lưu", "Remove bookmark"))
            .accessibilityIdentifier("bookmarks.remove." + card.id)
            .disabled(!canRemoveBookmark)
        }
        .buttonStyle(.plain).disabled(model.saving)
        .padding(10).speaklyPanel()
    }
}
#endif
