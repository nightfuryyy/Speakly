#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// The review queue is repopulated from saved web IDs; unknown IDs stay in
/// the backup and are never silently shown as another sentence.
public nonisolated enum ReviewRoute: Hashable, Sendable {
    case transfer
    case origin(ReviewOrigin)
    case mediaOrigin(MediaCardOrigin)
}

public struct ReviewScreen: View {
    private let model: ReviewModel
    private let openOrigin: @MainActor (ReviewOrigin) -> Void
    private let openMediaOrigin: (@MainActor (MediaCardOrigin) -> Void)?
    private let english: Bool
    private let onEditing: @MainActor (Bool) -> Void
    private let makeAudio: @MainActor () -> any PronunciationAudio
    private let onOpenPractice: (@MainActor () -> Void)?
    private let onOpenRoutine: (@MainActor () -> Void)?
    private let routineDue: Bool
    private let dictationRetryCount: Int
    private let onOpenDictation: (@MainActor () -> Void)?
    private let railAccessory: (@MainActor () -> AnyView)?
    @State private var reverse = false
    @State private var recall = false
    @State private var sentences: Bool
    @State private var scope: ReviewDeckScope = .all
    @State private var skipped = Set<String>()
    @State private var revealedID: String?
    private nonisolated enum Sheet: Identifiable {
        case edit(ReviewCard), delete(ReviewCard)

        var id: String {
            switch self {
            case .edit(let card): "edit:" + card.id
            case .delete(let card): "delete:" + card.id
            }
        }
    }

    @State private var presented: Sheet?
    @State private var query = ""
    @State private var offset = 0
    @State private var index = ReviewSearchIndex()
    @State private var results: ReviewSearchResult?
    @State private var searchFailed = false
    @FocusState private var editingSearch: Bool
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var typeSize

    public init(model: ReviewModel, english: Bool,
                makeAudio: @escaping @MainActor () -> any PronunciationAudio,
                openOrigin: @escaping @MainActor (ReviewOrigin) -> Void,
                openMediaOrigin: (@MainActor (MediaCardOrigin) -> Void)? = nil,
                onEditing: @escaping @MainActor (Bool) -> Void = { _ in }, showSavedSentences: Bool = true,
                onOpenPractice: (@MainActor () -> Void)? = nil, onOpenRoutine: (@MainActor () -> Void)? = nil,
                routineDue: Bool = false, dictationRetryCount: Int = 0,
                onOpenDictation: (@MainActor () -> Void)? = nil, railAccessory: (@MainActor () -> AnyView)? = nil) {
        _sentences = State(initialValue: showSavedSentences)
        self.openOrigin = openOrigin
        self.openMediaOrigin = openMediaOrigin
        self.makeAudio = makeAudio
        self.model = model
        self.english = english
        self.onEditing = onEditing
        self.onOpenPractice = onOpenPractice
        self.onOpenRoutine = onOpenRoutine
        self.routineDue = routineDue
        self.dictationRetryCount = dictationRetryCount
        self.onOpenDictation = onOpenDictation
        self.railAccessory = railAccessory
    }

    private var kind: ReviewKind { sentences ? .sentence : .flashcard }
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    public var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 12) {
                        header
                        Divider()
                        if let issue = model.issue {
                            ReviewProblem(issue: issue, english: english)
                            Button(t("Tải lại", "Reload")) { model.refresh() }
                                .buttonStyle(SpeaklySecondaryButtonStyle()).disabled(model.saving)
                        }
                        if let page = model.page {
                            if page.recovered {
                                Text(t("Bản lưu trước chỉ đọc. Bạn có thể xuất bản sao; hãy khôi phục dữ liệu để tiếp tục chỉnh sửa.",
                                       "The earlier snapshot is read-only. You can export a copy; restore your data to resume editing."))
                            }
                            if sentences {
                                quickStart(page)
                            }
                            if sentences && page.stars.isEmpty {
                                emptySavedSentences
                            } else {
                                reviewQueue(page)
                                if sentences && Set(page.stars).count > page.sentences.count {
                                    Text(t("Một số câu chưa có trong kho này. Mã câu vẫn được giữ trong bản sao lưu.",
                                           "Some lessons are unavailable. Their IDs are preserved in backups."))
                                        .font(.footnote)
                                }
                                collection(page)
                            }
                        } else if model.issue == nil {
                            ProgressView()
                        }
                    }
                    .padding(.horizontal, 14).padding(.top, 16)
                    .frame(maxWidth: 760)
                    .id("review.top")
                    if let page = model.page { footer(backupInFooter: sentences && page.stars.isEmpty) }
                }
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .top, spacing: 0) { modeRail }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: model.requestedSentenceList, initial: true) { _, request in
                guard let request else { return }
                sentences = request
                scope = .all
                skipped.removeAll()
                revealedID = nil
                editingSearch = false
                query = ""
                offset = 0
                model.requestedSentenceList = nil
                proxy.scrollTo("review.top", anchor: .top)
            }
            .onChange(of: sentences) {
                skipped.removeAll()
                revealedID = nil
                editingSearch = false
                query = ""
                offset = 0
                proxy.scrollTo("review.top", anchor: .top)
            }
        }
        .foregroundStyle(SpeaklyWeb.ink).speaklyPage()
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
        .onChange(of: query) { _, text in
            if text.count > 240 { query = String(text.prefix(240)) }
            offset = 0
        }
        .onChange(of: model.page?.searchIdentity) { _, _ in offset = 0 }
        .onChange(of: presented != nil, initial: true) { _, active in onEditing(active) }
        .task { if model.page == nil { model.refresh() } }
        // One app-owned presentation route. A destructive confirmation is
        // not anchored to a scrolling card or the retiring search keyboard.
        .sheet(item: $presented) { item in
            switch item {
            case .edit(let card):
                ReviewEditor(model: model, card: card, english: english)
            case .delete(let card):
                ReviewDeleteConfirmation(model: model, card: card, english: english)
            }
        }
        .onChange(of: phase) { _, state in
            if state != .active { revealedID = nil }
        }
        .onDisappear { revealedID = nil }
    }

    private var modeRail: some View {
        let layout = typeSize.isAccessibilitySize && railAccessory != nil
            ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            HStack(spacing: 8) {
                modeButton(t("Ôn câu đã lưu", "Saved sentences"), sentences, "review.sentences") { sentences = true }
                modeButton(t("Flashcard", "Flashcards"), !sentences, "review.flashcards") { sentences = false }
            }
            .frame(maxWidth: .infinity)
            if let railAccessory { railAccessory() }
        }
        .padding(.horizontal, 5).background(SpeaklyWeb.canvas)
        .overlay(alignment: .bottom) { Divider().allowsHitTesting(false) }
    }

    private func modeButton(_ title: String, _ selected: Bool, _ id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.subheadline.weight(selected ? .semibold : .regular))
                .foregroundStyle(selected ? SpeaklyWeb.accentDark : SpeaklyWeb.muted)
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 3).frame(minWidth: 44, minHeight: 44)
                .overlay(alignment: .bottom) {
                    if selected { Rectangle().fill(SpeaklyWeb.accent).frame(height: 2) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private var reviewTitle: some View {
        VStack(alignment: .leading, spacing: 2) {
            SpeaklyEyebrow(t("Ôn tập", "Review"))
            SpeaklyDisplay(t("Ôn tập", "Review"), style: .title)
                .accessibilityIdentifier("review.home.title")
        }
    }

    private var header: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: 8))
        return layout {
            reviewTitle.frame(maxWidth: .infinity, alignment: .leading)
            if let onOpenPractice {
                Button(action: onOpenPractice) {
                    Label(t("Về Luyện nói", "Back to Speaking"), systemImage: "arrow.left")
                }
                .buttonStyle(SpeaklySecondaryButtonStyle())
                .accessibilityIdentifier("review.openPractice")
                .disabled(model.saving)
            }
        }
    }

    private func quickStart(_ page: ReviewPage) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            // Give both actions an equal, full column. A prioritized flexible
            // HStack child otherwise starves the flashcard label of width.
            let count = typeSize >= .xxLarge || onOpenRoutine == nil ? 1 : 2
            let columns = Array(repeating: GridItem(.flexible(minimum: 44), spacing: 8), count: count)
            LazyVGrid(columns: columns, spacing: 8) {
                if let onOpenRoutine {
                    Button(action: onOpenRoutine) {
                        HStack(spacing: 10) {
                            Image(systemName: "play.fill").foregroundStyle(SpeaklyWeb.nightInk)
                                .frame(width: 32, height: 32)
                                .background(SpeaklyWeb.brandFill, in: RoundedRectangle(cornerRadius: 4))
                                .accessibilityHidden(true)
                            Text(t("Luyện 5 phút", "Practise for 5 minutes"))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.horizontal, 8).padding(.vertical, 6)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .foregroundStyle(SpeaklyWeb.nightInk)
                        .background {
                            RoundedRectangle(cornerRadius: SpeaklyWeb.cardRadius)
                                .fill(LinearGradient(colors: [SpeaklyWeb.night, Color(red: 0.27, green: 0.16, blue: 0.13)],
                                                     startPoint: .leading, endPoint: .trailing))
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("review.openRoutine")
                }
                Button { model.openScheduled(sentences: false) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.square.on.square")
                            .foregroundStyle(SpeaklyWeb.accentDark).accessibilityHidden(true)
                        Text(t("Ôn flashcard", "Review flashcards"))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 8).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(SpeaklyWeb.surfaceMuted, in: RoundedRectangle(cornerRadius: SpeaklyWeb.cardRadius))
                    .overlay { RoundedRectangle(cornerRadius: SpeaklyWeb.cardRadius).strokeBorder(SpeaklyWeb.line) }
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("review.startFlashcards")
            }
            .font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
            .buttonStyle(.plain).disabled(model.saving)
            if dictationRetryCount > 0, let onOpenDictation {
                Button(action: onOpenDictation) {
                    Label(t("Ôn lỗi nghe chép", "Review dictation mistakes") + " · " +
                          String(dictationRetryCount), systemImage: "ear")
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("review.openDictation")
            }
            TimelineView(.periodic(from: Date(), by: 60)) { context in
                let (cards, saved) = page.reviewCounts(now: context.date)
                let items: [String] = [
                    cards > 0 ? t("\(cards) thẻ", "\(cards) cards") : nil,
                    saved > 0 ? t("\(saved) câu ôn", "\(saved) saved sentences") : nil,
                    routineDue ? t("Lộ trình 5 phút", "Five-minute practice") : nil,
                    dictationRetryCount > 0 ? t("\(dictationRetryCount) lỗi nghe chép", "\(dictationRetryCount) dictation mistakes") : nil,
                ].compactMap { $0 }
                Text(items.isEmpty ? t("Không có bài đến hạn. Học bài mới nhé.", "Nothing due. Try a new exercise.")
                     : t("Đến hạn: ", "Due: ") + items.joined(separator: " · "))
                    .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                    .accessibilityIdentifier("review.dueStatus")
            }
        }
    }

    private var emptySavedSentences: some View {
        VStack(spacing: 10) {
            Image(systemName: "bookmark").font(.title2)
                .foregroundStyle(SpeaklyWeb.accentDark)
                .frame(width: 48, height: 48)
                .background(SpeaklyWeb.accentSoft, in: RoundedRectangle(cornerRadius: 4))
                .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(SpeaklyWeb.accentLine) }
                .accessibilityHidden(true)
            SpeaklyDisplay(t("Chưa có câu nào được lưu", "No saved sentences yet"), style: .title2)
                .accessibilityIdentifier("review.empty")
            Text(t("Nhấn “Lưu câu” trong bài luyện nói để thêm câu vào danh sách ôn tập.",
                   "Save a sentence in Speaking to add it to your review list."))
                .font(.subheadline).foregroundStyle(SpeaklyWeb.muted).lineSpacing(3)
        }
        .padding(.horizontal, 20).padding(.vertical, 24)
        .frame(maxWidth: .infinity, minHeight: 230)
        .multilineTextAlignment(.center)
        .background(SpeaklyWeb.surface, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(SpeaklyWeb.line).allowsHitTesting(false) }
    }

    private func reviewQueue(_ page: ReviewPage) -> some View {
        TimelineView(.periodic(from: Date(), by: 60)) { context in
            let due = page.queue(kind, deck: scope).summary(now: context.date, skipping: sentences ? [] : skipped)
            VStack(alignment: .leading, spacing: 14) {
                SpeaklyDisplay(sentences ? t("Ôn câu đã lưu", "Review saved sentences")
                                        : t("Ôn flashcard", "Flashcard review"), style: .title3)
                if !sentences {
                    Picker(t("Bộ thẻ để ôn", "Study deck"), selection: $scope) {
                        Text(t("Tất cả", "All")).tag(ReviewDeckScope.all)
                        Text(t("Giao tiếp cơ bản", "Starter")).tag(ReviewDeckScope.starter)
                        Text(t("Thẻ của tôi", "My cards")).tag(ReviewDeckScope.personal)
                    }
                    .accessibilityIdentifier("review.deck")
                    .onChange(of: scope) { _, _ in skipped.removeAll(); revealedID = nil }
                }
                Label(t("\(due.total) mục cần ôn", "\(due.total) to review"), systemImage: "clock")
                    .font(.system(.caption, design: .monospaced, weight: .medium))
                    .foregroundStyle(SpeaklyWeb.accentDark)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(SpeaklyWeb.accentSoft, in: RoundedRectangle(cornerRadius: 4))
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
                            .buttonStyle(SpeaklySecondaryButtonStyle())
                            .controlSize(.large)
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(SpeaklyWeb.surfaceMuted, in: RoundedRectangle(cornerRadius: 6))
                        .disabled(model.saving)
                        .id(card.id)
                        Button(t("Bỏ qua lượt này", "Skip for this session")) {
                            skipped.insert(card.id)
                            revealedID = nil
                        }
                        .disabled(model.saving)
                        .accessibilityIdentifier("review.skip")
                    }
                    original(card, page: page)
                } else {
                    Text(t("Bạn đã ôn hết lượt này.", "You’re all caught up."))
                        .accessibilityIdentifier("review.caughtUp")
                    if !sentences && !skipped.isEmpty {
                        Button(t("Ôn lại thẻ đã bỏ qua", "Show skipped cards again")) { skipped.removeAll() }
                            .accessibilityIdentifier("review.clearSkipped")
                    }
                }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).speaklyPanel()
        }
    }

    private func footer(backupInFooter: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                SpeaklyBrandMark().frame(width: 28, height: 28)
                Text("Speakly").font(.headline)
            }
            SpeaklyDisplay(t("Mỗi ngày một câu, nói rõ hơn một chút.",
                             "A sentence a day. Speak a little more clearly."), style: .title)
            Text(t("Luyện phát âm, hội thoại, nghe chép và phỏng vấn tiếng Anh.",
                   "Practise English pronunciation, conversation, dictation and interviews."))
                .font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
            SpeaklyEyebrow(t("Quyền riêng tư & dữ liệu", "Privacy & data"))
            Text(t("Tiến độ được lưu trên thiết bị theo mặc định.",
                   "Progress is saved on this device by default."))
                .font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
            if backupInFooter { backupLink }
        }
        .padding(.horizontal, 14).padding(.vertical, 28)
        .frame(maxWidth: 760, alignment: .leading)
        .frame(maxWidth: .infinity)
        .background(SpeaklyWeb.surfaceMuted)
        .overlay(alignment: .top) { Divider().allowsHitTesting(false) }
    }

    private var backupLink: some View {
        NavigationLink(value: ReviewRoute.transfer) {
            Label(t("Sao lưu và khôi phục", "Backup and restore"), systemImage: "arrow.up.arrow.down")
        }
        .buttonStyle(SpeaklySecondaryButtonStyle())
        .accessibilityIdentifier("review.transfer.open")
        .disabled(model.saving)
    }

    private var collectionSearch: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(SpeaklyWeb.muted).accessibilityHidden(true)
            TextField(t("Tìm thẻ hoặc câu", "Find a card or sentence"), text: $query)
                .textFieldStyle(.plain).autocorrectionDisabled().textInputAutocapitalization(.never)
                .submitLabel(.search).focused($editingSearch).onSubmit { editingSearch = false }
                .accessibilityIdentifier("review.collection.search")
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").frame(width: 44, height: 44) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(t("Xóa tìm kiếm", "Clear search"))
            }
        }
        .padding(.horizontal, 10).frame(minHeight: 44)
        .background(SpeaklyWeb.surfaceMuted, in: RoundedRectangle(cornerRadius: 4))
        .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(SpeaklyWeb.lineStrong).allowsHitTesting(false) }
    }

    @ViewBuilder
    private func collection(_ page: ReviewPage) -> some View {
        let request = ReviewSearchRequest(page: page, kind: kind, needle: query, offset: offset)
        let displayed = results?.request == request ? results : nil
        VStack(alignment: .leading, spacing: 10) {
            let count = displayed.map { " (\($0.total))" } ?? ""
            SpeaklyDisplay((sentences ? t("Câu đã lưu", "Saved sentences") : t("Danh sách", "Collection")) + count,
                           style: .title3)
            if !sentences {
                Button {
                    editingSearch = false
                    model.clearIssue()
                    presented = .edit(ReviewCard(id: UUID().uuidString.lowercased(), front: "", back: ""))
                } label: {
                    Label(t("Thêm thẻ", "New card"), systemImage: "plus.rectangle")
                }
                .buttonStyle(SpeaklySecondaryButtonStyle()).disabled(!model.canEdit)
                .accessibilityIdentifier("review.add")
            }
            backupLink
            collectionSearch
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
                    .buttonStyle(SpeaklySecondaryButtonStyle())
                }
            } else if searchFailed {
                Text(t("Chưa lọc được danh sách.", "Could not filter the collection."))
            } else {
                ProgressView(t("Đang lọc…", "Filtering…"))
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).speaklyPanel()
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
        } else if let origin = MediaCardOrigin(card.source), let openMediaOrigin {
            Button { openMediaOrigin(origin) } label: {
                Label(t("Mở lại đúng câu nguồn", "Open original media line"), systemImage: "play.rectangle")
                    .frame(minHeight: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("review.mediaSource." + card.id)
        } else {
            Text(t("Thẻ tự tạo không có câu gốc trong kho.", "No bundled source is linked to this custom card."))
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func study(_ card: ReviewCard) -> some View {
        let translation = sentenceTranslation(card)
        return VStack(alignment: .leading, spacing: 12) {
            Text(translation ?? missingSentenceTranslation).font(.system(.title2, design: .serif))
                .accessibilityIdentifier("review.front")
            if revealedID == card.id {
                Text(card.front).font(.title3)
                    .accessibilityIdentifier("review.solution")
                if let example = card.example, !example.isEmpty {
                    Text(example).foregroundStyle(.secondary)
                }
                SavedSentenceSample(text: card.front, english: english, saving: model.saving, makeAudio: makeAudio)
                Text(t("Bạn nhớ câu này đến đâu?", "How well did you remember it?"))
                    .font(.callout)
                ViewThatFits(in: .horizontal) {
                    HStack { grades(card.id) }
                    VStack(alignment: .leading) { grades(card.id) }
                }
                .buttonStyle(SpeaklySecondaryButtonStyle())
                .controlSize(.large)
            } else {
                Text(translation == nil
                     ? t("Bạn vẫn có thể mở đáp án để nghe và luyện câu này.",
                         "You can still reveal the English to listen and practise.")
                     : t("Thử nói câu này bằng tiếng Anh trước khi xem đáp án.",
                         "Try saying the sentence in English before you reveal the answer."))
                    .font(.callout).foregroundStyle(.secondary)
                Button(t("Xem đáp án", "Reveal answer")) { revealedID = card.id }
                    .accessibilityIdentifier("review.reveal")
                    .buttonStyle(SpeaklyPrimaryButtonStyle())
            }
        }
        .disabled(model.saving)
        .id(card.id)
    }

    private func sentenceTranslation(_ card: ReviewCard) -> String? {
        let translation = card.back.trimmingCharacters(in: .whitespacesAndNewlines)
        return translation.isEmpty ? nil : translation
    }

    private var missingSentenceTranslation: String {
        t("Chưa có bản dịch tiếng Việt.", "No Vietnamese translation is available.")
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
        .disabled(!model.canEdit)
    }

    private func row(_ card: ReviewCard, due: ReviewInterval?) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                Text(sentences ? card.front : card.back)
                if let due {
                    Text(Date(timeIntervalSince1970: due.dueAt / 1_000), format: .dateTime.day().month().year().hour().minute())
                        .font(.caption)
                }
                if let page = model.page { original(card, page: page) }
                if sentences {
                    Button(t("Bỏ lưu", "Remove bookmark")) { model.change(.toggle(card.id)) }
                        .disabled(!model.canEdit)
                } else if !card.id.hasPrefix("starter-") {
                    HStack {
                        Button(t("Sửa", "Edit")) {
                            editingSearch = false
                            model.clearIssue()
                            presented = .edit(card)
                        }
                        .accessibilityIdentifier("review.collection.edit")
                        .disabled(!model.canEdit)
                        Button(t("Xóa", "Delete"), role: .destructive) {
                            editingSearch = false
                            model.clearIssue()
                            presented = .delete(card)
                        }
                        .accessibilityIdentifier("review.collection.delete")
                        .disabled(!model.canEdit)
                    }
                }
            }
            .buttonStyle(SpeaklySecondaryButtonStyle())
            .disabled(model.saving)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            // Collapsed saved-sentence rows do not spoil the active recall.
            // Expanding a row is a separate, explicit peek.
            Text(sentences ? (sentenceTranslation(card) ?? missingSentenceTranslation) : card.front)
        }
        .disclosureGroupStyle(ReviewCollectionDisclosure(id: "review.collection.row." + card.id, english: english))
    }
}

/// Exists only while the answer is revealed. Leaving it stops the local sample.
private struct SavedSentenceSample: View {
    let text: String
    let english: Bool
    let saving: Bool
    let makeAudio: @MainActor () -> any PronunciationAudio
    @State private var player: PronunciationPlayback?

    var body: some View {
        let playing = player?.state == .playback
        VStack(alignment: .leading, spacing: 4) {
            Button {
                if playing { player?.cancel(); return }
                let source = player ?? PronunciationPlayback(makeAudio())
                player = source
                source.play(PronunciationSample(text: text))
            } label: {
                Label(playing ? (english ? "Stop" : "Dừng phát") : (english ? "Listen to sample" : "Nghe mẫu"),
                      systemImage: playing ? "stop.fill" : "speaker.wave.2")
                    .frame(minHeight: 44)
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("review.listen")
            if player?.error != nil {
                Text(english ? "Can’t play the sample. Check the English voice on this device and try again."
                     : "Không phát được mẫu. Hãy kiểm tra giọng tiếng Anh trên máy rồi thử lại.")
                    .font(.footnote)
            }
        }
        .onChange(of: saving) { _, active in if active { player?.cancel() } }
        .onDisappear { player?.cancel() }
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
private struct ReviewDeleteConfirmation: View {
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
        .interactiveDismissDisabled(model.saving)
        .task {
            if model.issue == .duplicateCard { model.clearIssue() }
            if model.page == nil, !model.saving { model.refresh() }
        }
    }
}

public struct ReviewProgressScreen: View {
    private let model: ReviewModel
    private let english: Bool
    private let openTopic: ((String) -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.timeZone) private var timeZone
    @ScaledMetric(relativeTo: .title2) private var kpiSize: CGFloat = 24

    public init(model: ReviewModel, english: Bool, openTopic: ((String) -> Void)? = nil) {
        self.model = model; self.english = english; self.openTopic = openTopic
    }

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    SpeaklyEyebrow(t("Tiến độ", "Progress"))
                    SpeaklyDisplay(t("Tiến độ của bạn", "Your progress"), style: .title)
                        .accessibilityIdentifier("progress.home.title")
                }
                Divider()
                if let issue = model.issue {
                    ReviewProblem(issue: issue, english: english)
                    Button(t("Tải lại", "Reload")) { model.refresh() }
                        .buttonStyle(SpeaklySecondaryButtonStyle()).disabled(model.saving)
                }
                if let page = model.page {
                    let done = Set(page.stats.done)
                    let known = done.intersection(page.catalog.rows.map(\.id))
                    TimelineView(.periodic(from: Date(), by: 60)) { context in
                        let stats = page.stats
                        let total = stats.days.values.reduce(Decimal(0)) { $0 + Decimal($1) }
                        let columns = typeSize.isAccessibilitySize || typeSize >= .xxLarge ? 1 : 3
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .top), count: columns), spacing: 8) {
                            metric("\(streak(stats.days, now: context.date))", t("Ngày liên tiếp", "Day streak"),
                                   "flame", SpeaklyWeb.gold, SpeaklyWeb.goldSoft, columns, "streak")
                            metric(total.formatted(), t("Lượt ghi âm", "Recordings"),
                                   "mic", SpeaklyWeb.accentDark, SpeaklyWeb.accentSoft, columns, "recordings")
                            metric("\(known.count)/\(page.catalog.rows.count)", t("Câu đã luyện", "Sentences practised"),
                                   "checkmark.circle", SpeaklyWeb.emerald, SpeaklyWeb.emeraldSoft, columns, "sentences")
                        }
                    }
                    topics(page, done: known)
                    VStack(alignment: .leading, spacing: 10) {
                        SpeaklyDisplay(t("Lịch sử luyện tập", "Practice history"), style: .title3)
                        detail(t("Câu đã luyện", "Sentences practised"), done.count)
                        detail(t("Ngày đã luyện", "Days practised"), page.stats.days.count)
                        detail(t("Câu đã lưu", "Bookmarked"), Set(page.stars).count)
                        detail(t("Thẻ tự tạo", "Your cards"), page.deck.cards.count)
                        Text(t("Tính cả lịch sử đã nhập. Bản ghi âm có tiếng trong bài luyện nói được tính vào tiến độ.",
                               "Includes imported history. Successful recordings in Speaking count toward progress."))
                            .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                    }.padding(16).speaklyPanel()
                    VStack(alignment: .leading, spacing: 10) {
                        SpeaklyDisplay(t("Có thể ôn ngay", "Ready for review"), style: .title3)
                        TimelineView(.periodic(from: Date(), by: 60)) { context in
                            let cards = page.queue(.flashcard).summary(now: context.date)
                            let sentences = page.queue(.sentence).summary(now: context.date)
                            VStack(alignment: .leading, spacing: 8) {
                                detail(t("Thẻ đến hạn", "Due cards"), cards.dueCount)
                                detail(t("Thẻ mới", "New cards"), cards.newCount)
                                detail(t("Câu đến hạn", "Due sentences"), sentences.dueCount)
                                detail(t("Câu mới", "New sentences"), sentences.newCount)
                            }
                        }
                    }.padding(16).speaklyPanel()
                } else if model.issue == nil {
                    ProgressView()
                }
            }
            .foregroundStyle(SpeaklyWeb.ink).padding(14)
            .frame(maxWidth: 960).frame(maxWidth: .infinity)
        }
        .speaklyPage()
        .navigationTitle(t("Tiến độ", "Progress")).toolbar(.hidden, for: .navigationBar)
        .task { if model.page == nil, !model.saving { model.refresh() } }
    }

    // Web allows yesterday to keep a streak active until the end of today.
    private func streak(_ days: [String: Int], now: Date) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var next = calendar.startOfDay(for: now)
        func count(_ date: Date) -> Int { days[SpeakingStats.localDay(date, timeZone: timeZone)] ?? 0 }
        if count(next) == 0 {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: next) else { return 0 }
            next = yesterday
        }
        var n = 0
        while n < days.count, count(next) > 0 {
            n += 1
            guard let before = calendar.date(byAdding: .day, value: -1, to: next) else { break }
            next = before
        }
        return n
    }

    private func metric(_ value: String, _ label: String, _ icon: String, _ tint: Color, _ fill: Color,
                        _ columns: Int, _ id: String) -> some View {
        let row = columns == 1
        let layout = row ? AnyLayout(HStackLayout(alignment: .center, spacing: 12))
                         : AnyLayout(VStackLayout(alignment: .center, spacing: 7))
        return layout {
            Image(systemName: icon).font(.title3).foregroundStyle(tint)
                .frame(width: 38, height: 38).background(fill, in: RoundedRectangle(cornerRadius: 4))
                .accessibilityHidden(true)
            VStack(alignment: row ? .leading : .center, spacing: 3) {
                Text(value).font(.system(size: kpiSize, design: .serif)).monospacedDigit()
                    .minimumScaleFactor(0.65).lineLimit(1).foregroundStyle(SpeaklyWeb.ink)
                Text(label).font(.caption).foregroundStyle(SpeaklyWeb.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(row ? .leading : .center)
        .padding(.horizontal, row ? 14 : 6).padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: row ? 0 : 122, alignment: row ? .leading : .top)
        .speaklyPanel().accessibilityElement(children: .ignore)
        .accessibilityLabel(label).accessibilityValue(value)
        .accessibilityIdentifier("progress.metric." + id)
    }

    private func detail(_ label: String, _ value: Int) -> some View {
        LabeledContent(label) { Text("\(value)").monospacedDigit() }
    }

    private func topics(_ page: ReviewPage, done: Set<String>) -> some View {
        let groups = Dictionary(grouping: page.catalog.rows) { $0.source ?? "" }
        // The exported source order is the same as web TopicList, not alphabetic.
        let titles = page.catalog.rows.filter { $0.id.hasSuffix("-0") }.compactMap(\.source)
        return VStack(alignment: .leading, spacing: 0) {
            SpeaklyDisplay(t("Tiến độ theo chủ đề", "Progress by topic"), style: .title2)
                .accessibilityIdentifier("progress.topics.title")
            Text(t("Mỗi câu được đánh dấu khi bạn hoàn thành một bản ghi có âm thanh. Lượt ghi âm gồm các bài luyện nói và lịch sử đã nhập.",
                   "Finish a recording with sound to mark a sentence as practised. Recordings include Speaking exercises and imported history."))
                .font(.footnote).lineSpacing(4).foregroundStyle(SpeaklyWeb.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 10).padding(.bottom, 20)
            ForEach(Array(titles.enumerated()), id: \.offset) { slot, title in
                if let cards = groups[title], let first = cards.first {
                    let count = cards.filter { done.contains($0.id) }.count
                    let label = HomeTopicText.label(title, english: english)
                    let value = t("\(count)/\(cards.count) câu", "\(count)/\(cards.count) sentences")
                    Divider()
                    if let openTopic {
                        Button {
                            openTopic(cards.first(where: { !done.contains($0.id) })?.id ?? first.id)
                        } label: { topicLine(label, count, cards.count, value, slot, linked: true) }
                            .buttonStyle(.plain)
                            .accessibilityLabel(label).accessibilityValue(value)
                            .accessibilityHint(t("Mở bài luyện theo chủ đề", "Open this topic"))
                            .accessibilityIdentifier("progress.topic." + first.id)
                    } else {
                        topicLine(label, count, cards.count, value, slot, linked: false)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(label).accessibilityValue(value)
                            .accessibilityIdentifier("progress.topic." + first.id)
                    }
                }
            }
        }
        .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading).speaklyPanel()
    }

    private func topicLine(_ label: String, _ n: Int, _ total: Int, _ value: String, _ slot: Int, linked: Bool) -> some View {
        let progress = Double(n) / Double(max(1, total))
        return HStack(alignment: .center, spacing: 10) {
            SpeaklyTopicArt(slot: slot)
            VStack(alignment: .leading, spacing: 9) {
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text(label).font(.subheadline.weight(.semibold)).fixedSize()
                        Spacer(minLength: 4)
                        Text(value).fixedSize().font(.system(.caption2, design: .monospaced))
                            .foregroundStyle(SpeaklyWeb.muted)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(label).font(.subheadline.weight(.semibold))
                        Text(value).font(.system(.caption2, design: .monospaced)).foregroundStyle(SpeaklyWeb.muted)
                    }
                }
                GeometryReader { bounds in
                    Capsule().fill(SpeaklyWeb.surfaceMuted)
                        .overlay(alignment: .leading) {
                            Capsule().fill(SpeaklyWeb.accent).frame(width: bounds.size.width * progress)
                        }
                }
                .frame(height: 4).accessibilityHidden(true)
            }
            if linked {
                Image(systemName: "chevron.right").font(.caption)
                    .foregroundStyle(SpeaklyWeb.muted).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 4).padding(.vertical, 15)
        .frame(maxWidth: .infinity, minHeight: 66, alignment: .leading).contentShape(Rectangle())
    }
}
#endif
