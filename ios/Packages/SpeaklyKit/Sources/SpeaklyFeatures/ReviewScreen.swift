#if os(iOS)
import SpeaklyCore
import SwiftUI

/// The review queue is repopulated from saved web IDs; unknown IDs stay in
/// the backup and are never silently shown as another sentence.
public nonisolated enum ReviewRoute: Hashable, Sendable {
    case transfer
    case origin(ReviewOrigin)
}

public struct ReviewScreen: View {
    private let model: ReviewModel
    private let openOrigin: @MainActor (ReviewOrigin) -> Void
    private let english: Bool
    private let onEditing: @MainActor (Bool) -> Void
    private let makeAudio: @MainActor () -> any PronunciationAudio
    @State private var reverse = false
    @State private var recall = false
    @State private var sentences = false
    @State private var revealedID: String?
    @State private var editor: ReviewCard?
    @State private var deleting: ReviewCard?
    @State private var query = ""
    @State private var offset = 0
    @State private var index = ReviewSearchIndex()
    @State private var results: ReviewSearchResult?
    @State private var searchFailed = false
    @Environment(\.scenePhase) private var phase

    public init(model: ReviewModel, english: Bool,
                makeAudio: @escaping @MainActor () -> any PronunciationAudio,
                openOrigin: @escaping @MainActor (ReviewOrigin) -> Void,
                onEditing: @escaping @MainActor (Bool) -> Void = { _ in }) {
        self.openOrigin = openOrigin
        self.makeAudio = makeAudio
        self.model = model
        self.english = english
        self.onEditing = onEditing
    }

    private var kind: ReviewKind { sentences ? .sentence : .flashcard }
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    public var body: some View {
        List {
            if let issue = model.issue {
                Section {
                    ReviewProblem(issue: issue, english: english)
                    Button(t("Tải lại", "Reload")) { model.refresh() }.disabled(model.saving)
                }
            }
            if let page = model.page {
                if page.recovered {
                    Text(t("Đã khôi phục bản lưu trước. Hãy xuất bản sao trước khi sửa thêm.",
                           "Using a previous snapshot. Export a copy before editing."))
                }
                Picker(t("Loại nội dung", "Type"), selection: $sentences) {
                    Text(t("Thẻ từ", "Flashcards")).tag(false)
                    Text(t("Câu đã lưu", "Saved sentences"))
                        .accessibilityIdentifier("review.sentences")
                        .tag(true)
                }
                .pickerStyle(.segmented)
                .onChange(of: sentences) { revealedID = nil; query = ""; offset = 0 }

                TimelineView(.periodic(from: Date(), by: 60)) { context in
                    let due = page.queue(kind).summary(now: context.date)
                    VStack(alignment: .leading, spacing: 14) {
                        Text(t("\(due.total) mục cần ôn", "\(due.total) to review"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        if let card = due.first {
                            if sentences {
                                study(card)
                            } else {
                                let newCount = due.newCount
                                Text(t("\(newCount) thẻ mới · \(due.total - newCount) thẻ đến hạn",
                                       "\(newCount) new · \(due.total - newCount) due"))
                                    .font(.caption)
                                RecallCardView(card: card, english: english, reverse: $reverse, recall: $recall,
                                               makeAudio: makeAudio) {
                                    ViewThatFits(in: .horizontal) {
                                        HStack { grades(card.id) }
                                        VStack(alignment: .leading) { grades(card.id) }
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.large)
                                }
                                .disabled(model.saving)
                                .id(card.id)
                            }
                            original(card, page: page)
                        } else {
                            Text(sentences && page.stars.isEmpty
                                 ? t("Bấm dấu trang trong Luyện nói để lưu câu.", "Bookmark a sentence in Practice.")
                                 : t("Bạn đã ôn hết lượt này.", "You’re all caught up."))
                                .accessibilityIdentifier("review.caughtUp")
                        }
                    }
                    .padding(.vertical, 8)
                }
                if sentences && Set(page.stars).count > page.sentences.count {
                    Text(t("Một số câu chưa có trong kho này. Mã câu vẫn được giữ trong bản sao lưu.",
                           "Some lessons are unavailable. Their IDs are preserved in backups."))
                        .font(.footnote)
                }
                tools
                collection(page)
            } else if model.issue == nil {
                ProgressView()
            }
        }
        .searchable(text: $query, prompt: t("Tìm thẻ hoặc câu", "Find a card or sentence"))
        .scrollDismissesKeyboard(.immediately)
        .navigationTitle(t("Ôn tập", "Review"))
        .onChange(of: query) { _, text in
            if text.count > 240 { query = String(text.prefix(240)) }
            offset = 0
        }
        .onChange(of: model.page?.searchIdentity) { _, _ in offset = 0 }
        .onChange(of: editor != nil || deleting != nil, initial: true) { _, active in onEditing(active) }
        .onChange(of: model.requestedSentenceList, initial: true) { _, request in
            guard let request else { return }
            sentences = request
            revealedID = nil
            query = ""
            model.requestedSentenceList = nil
        }
        .task { if model.page == nil { model.refresh() } }
        .sheet(item: $editor) { card in
            ReviewEditor(model: model, card: card, english: english)
        }
        .confirmationDialog(t("Xóa thẻ và lịch ôn?", "Delete the card and its schedule?"),
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            presenting: deleting) { card in
            Button(t("Xóa", "Delete"), role: .destructive) { model.change(.delete(card.id)) }
                .accessibilityIdentifier("review.collection.confirmDelete")
            Button(t("Hủy", "Cancel"), role: .cancel) {}
        }
        .onChange(of: phase) { _, state in
            if state != .active { revealedID = nil }
        }
    }

    @ViewBuilder
    private func collection(_ page: ReviewPage) -> some View {
        let request = ReviewSearchRequest(page: page, kind: kind, needle: query, offset: offset)
        let displayed = results?.request == request ? results : nil
        Section {
            if let displayed {
                if displayed.total == 0 {
                    Text(t("Không có mục phù hợp.", "No matches."))
                        .accessibilityIdentifier("review.collection.empty")
                }
                ForEach(displayed.cards) { card in
                    row(card, due: page.intervals(kind)[card.id])
                }
                if displayed.total > ReviewSearchRequest.pageSize {
                    HStack {
                        Button(t("Trước", "Previous")) { offset = max(0, offset - ReviewSearchRequest.pageSize) }
                            .disabled(offset == 0)
                        Spacer()
                        Button(t("Tiếp", "Next")) { offset += ReviewSearchRequest.pageSize }
                            .disabled(offset + displayed.cards.count >= displayed.total)
                    }
                    .buttonStyle(.bordered)
                }
            } else if searchFailed {
                Text(t("Chưa lọc được danh sách.", "Could not filter the collection."))
            } else {
                ProgressView(t("Đang lọc…", "Filtering…"))
            }
        } header: {
            let count = displayed.map { " (\($0.total))" } ?? ""
            Text(t("Danh sách", "Collection") + count)
        }
        .task(id: request) {
            searchFailed = false
            do {
                if !request.needle.isEmpty { try await Task.sleep(for: .milliseconds(180)) }
                let found = try await index.result(request, in: page)
                try Task.checkCancellation()
                guard let active = model.page,
                      request == ReviewSearchRequest(page: active, kind: kind, needle: query, offset: offset)
                else { return }
                results = found
            } catch is CancellationError {
                return
            } catch {
                if !Task.isCancelled { searchFailed = true }
            }
        }
    }

    @ViewBuilder private func original(_ card: ReviewCard, page: ReviewPage) -> some View {
        if let origin = page.source(of: card, kind: kind) {
            Button { openOrigin(origin) } label: {
                Label(t("Luyện trong bài gốc", "Practise in context"), systemImage: "text.book.closed")
                    .frame(minHeight: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("review.source." + card.id)
        } else {
            Text(t("Thẻ tự tạo không có câu gốc trong kho.", "No bundled source is linked to this custom card."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func study(_ card: ReviewCard) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(card.front).font(.title2.bold())
                .accessibilityIdentifier("review.front")
            if revealedID == card.id {
                Text(card.back).font(.title3)
                if let example = card.example, !example.isEmpty {
                    Text(example).foregroundStyle(.secondary)
                }
                Text(t("Bạn nhớ câu này đến đâu?", "How well did you remember it?"))
                    .font(.callout)
                ViewThatFits(in: .horizontal) {
                    HStack { grades(card.id) }
                    VStack(alignment: .leading) { grades(card.id) }
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            } else {
                Button(t("Xem nghĩa", "Reveal answer")) { revealedID = card.id }
                    .accessibilityIdentifier("review.reveal")
                    .buttonStyle(.borderedProminent)
            }
        }.disabled(model.saving)
    }

    @ViewBuilder private func grades(_ id: String) -> some View {
        grade(id, .again, t("Khó", "Again"), "again")
        grade(id, .good, t("Vừa", "Good"), "good")
        grade(id, .easy, t("Dễ", "Easy"), "easy")
    }

    private func grade(_ id: String, _ value: ReviewGrade, _ title: String, _ label: String) -> some View {
        Button(title) {
            model.change(.grade(kind, id, value, Date().timeIntervalSince1970 * 1_000)) { revealedID = nil }
        }
        .accessibilityIdentifier("review.grade." + label)
    }

    private var tools: some View {
        Section {
            if !sentences {
                Button {
                    model.clearIssue()
                    editor = ReviewCard(id: UUID().uuidString.lowercased(), front: "", back: "")
                } label: {
                    Label(t("Thêm thẻ", "New card"), systemImage: "plus.rectangle")
                }
                .accessibilityIdentifier("review.add")
            }
            NavigationLink(value: ReviewRoute.transfer) {
                Label(t("Sao lưu và khôi phục", "Backup and restore"), systemImage: "arrow.up.arrow.down")
            }
            .accessibilityIdentifier("review.transfer.open")
        }.disabled(model.saving)
    }

    private func row(_ card: ReviewCard, due: ReviewInterval?) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                Text(card.back)
                if let due {
                    Text(Date(timeIntervalSince1970: due.dueAt / 1_000), format: .dateTime.day().month().year().hour().minute())
                        .font(.caption)
                }
                if let page = model.page { original(card, page: page) }
                if sentences {
                    Button(t("Bỏ lưu", "Remove bookmark")) { model.change(.toggle(card.id)) }
                } else if !card.id.hasPrefix("starter-") {
                    HStack {
                        Button(t("Sửa", "Edit")) { model.clearIssue(); editor = card }
                            .accessibilityIdentifier("review.collection.edit")
                        Button(t("Xóa", "Delete"), role: .destructive) { deleting = card }
                            .accessibilityIdentifier("review.collection.delete")
                    }
                }
            }
            .buttonStyle(.bordered)
            .disabled(model.saving)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text(card.front)
        }
        .disclosureGroupStyle(ReviewCollectionDisclosure(id: "review.collection.row." + card.id, english: english))
    }
}

/// The collection's entire heading opens the card. The disclosure arrow is
/// decorative; VoiceOver and touch use the same explicit, 44-point button.
private struct ReviewCollectionDisclosure: DisclosureGroupStyle {
    let id: String
    let english: Bool

    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                configuration.isExpanded.toggle()
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    configuration.label
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: configuration.isExpanded ? "chevron.down" : "chevron.forward")
                        .font(.caption.weight(.semibold)).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(configuration.isExpanded
                                ? (english ? "Expanded" : "Đã mở")
                                : (english ? "Collapsed" : "Đã thu"))
            .accessibilityIdentifier(id)
            if configuration.isExpanded { configuration.content }
        }
    }
}

private struct ReviewProblem: View {
    let issue: ReviewDataError
    let english: Bool
    var body: some View {
        switch issue {
        case .duplicateCard:
            Text(english ? "A card with this content already exists." : "Đã có thẻ trùng nội dung.")
        case .staleRevision:
            Text(english ? "The collection changed. Check the new version first."
                 : "Kho thẻ đã thay đổi. Hãy kiểm tra lại trước khi sửa.")
        default:
            Text(english ? "Couldn’t read or save the data. Try again. (REVIEW_DATA)"
                 : "Chưa đọc hoặc lưu được dữ liệu. Hãy thử lại. (REVIEW_DATA)")
        }
    }
}

private struct ReviewEditor: View {
    let model: ReviewModel
    let card: ReviewCard
    let english: Bool
    @State private var front: String
    @State private var back: String
    @State private var example: String
    @Environment(\.dismiss) private var dismiss

    init(model: ReviewModel, card: ReviewCard, english: Bool) {
        self.model = model
        self.card = card
        self.english = english
        _front = State(initialValue: card.front)
        _back = State(initialValue: card.back)
        _example = State(initialValue: card.example ?? "")
    }

    private var invalid: Bool {
        [front, back].contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || $0.utf16.count > 400 }
            || example.utf16.count > 600
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(english ? "Front" : "Mặt trước", text: $front, axis: .vertical)
                        .accessibilityIdentifier("card.front")
                    TextField(english ? "Back" : "Mặt sau", text: $back, axis: .vertical)
                        .accessibilityIdentifier("card.back")
                    TextField(english ? "Example" : "Ví dụ", text: $example, axis: .vertical)
                } footer: {
                    Text(english ? "400 characters per side. Up to 600 for the example."
                         : "Mỗi mặt tối đa 400 ký tự. Ví dụ tối đa 600 ký tự.")
                }
                if let issue = model.issue { ReviewProblem(issue: issue, english: english) }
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
                    .disabled(invalid || model.saving)
                }
            }
        }
        .interactiveDismissDisabled(model.saving)
    }
}

public struct ReviewProgressScreen: View {
    private let model: ReviewModel
    private let english: Bool
    public init(model: ReviewModel, english: Bool) {
        self.model = model
        self.english = english
    }

    public var body: some View {
        List {
            if let page = model.page {
                Section(english ? "Practice history" : "Lịch sử luyện tập") {
                    LabeledContent(english ? "Sentences practised" : "Câu đã luyện", value: "\(Set(page.stats.done).count)")
                    LabeledContent(english ? "Days practised" : "Ngày đã luyện", value: "\(page.stats.days.count)")
                    LabeledContent(english ? "Bookmarked" : "Câu đã lưu", value: "\(Set(page.stars).count)")
                    LabeledContent(english ? "Your cards" : "Thẻ tự tạo", value: "\(page.deck.cards.count)")
                }
                Section(english ? "Ready for review" : "Có thể ôn ngay") {
                    TimelineView(.periodic(from: Date(), by: 60)) { context in
                        let cards = page.queue(.flashcard).summary(now: context.date)
                        let sentences = page.queue(.sentence).summary(now: context.date)
                        VStack(spacing: 12) {
                            LabeledContent(english ? "Due cards" : "Thẻ đến hạn", value: "\(cards.dueCount)")
                            LabeledContent(english ? "New cards" : "Thẻ mới", value: "\(cards.newCount)")
                            LabeledContent(english ? "Due sentences" : "Câu đến hạn", value: "\(sentences.dueCount)")
                            LabeledContent(english ? "New sentences" : "Câu mới", value: "\(sentences.newCount)")
                        }
                    }
                }
                Text(english ? "Counts include imported history. New speaking entries count after a successful café recording."
                     : "Tính cả lịch sử đã nhập. Với bài cà phê, hệ thống ghi nhận khi bạn ghi âm thành công.")
                    .font(.footnote)
            } else if let issue = model.issue {
                ReviewProblem(issue: issue, english: english)
            } else { ProgressView() }
        }
        .navigationTitle(english ? "Progress" : "Tiến độ")
    }
}
#endif
