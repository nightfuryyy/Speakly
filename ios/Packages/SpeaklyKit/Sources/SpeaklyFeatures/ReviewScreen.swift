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
    let model: ReviewModel
    private let openOrigin: @MainActor (ReviewOrigin) -> Void
    private let openMediaOrigin: (@MainActor (MediaCardOrigin) -> Void)?
    private let english: Bool
    private let onEditing: @MainActor (Bool) -> Void
    private let makeAudio: @MainActor () -> any PronunciationAudio
    let onOpenPractice: (@MainActor () -> Void)?
    private let onOpenRoutine: (@MainActor () -> Void)?
    private let routineDue: Bool
    private let dictationRetryCount: Int
    private let onOpenDictation: (@MainActor () -> Void)?
    private let dictation: (any SpeechDictation)?
    @State private var reverse = false
    @State private var recall = false
    @State var sentences: Bool
    @State private var scope: ReviewDeckScope = .all
    @State private var session = ReviewSession()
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
    @Environment(\.dynamicTypeSize) var typeSize

    public init(model: ReviewModel, english: Bool,
                makeAudio: @escaping @MainActor () -> any PronunciationAudio,
                openOrigin: @escaping @MainActor (ReviewOrigin) -> Void,
                openMediaOrigin: (@MainActor (MediaCardOrigin) -> Void)? = nil,
                onEditing: @escaping @MainActor (Bool) -> Void = { _ in }, showSavedSentences: Bool = true,
                onOpenPractice: (@MainActor () -> Void)? = nil, onOpenRoutine: (@MainActor () -> Void)? = nil,
                routineDue: Bool = false, dictationRetryCount: Int = 0,
                onOpenDictation: (@MainActor () -> Void)? = nil,
                dictation: (any SpeechDictation)? = nil) {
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
        self.dictation = dictation
    }

    private var kind: ReviewKind { sentences ? .sentence : .flashcard }
    func t(_ vi: String, _ en: String) -> String { english ? en : vi }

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
                    .padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 24)
                    .frame(maxWidth: 760)
                    .id("review.top")
                }
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .top, spacing: 0) { modeRail }
            .scrollDismissesKeyboard(.interactively)
            .sensoryFeedback(.impact(weight: .medium), trigger: session.gradedCount) { old, new in new > old }
            .onChange(of: model.requestedSentenceList, initial: true) { _, request in
                guard let request else { return }
                sentences = request
                scope = .all
                session.reset()
                revealedID = nil
                editingSearch = false
                query = ""
                offset = 0
                model.requestedSentenceList = nil
                proxy.scrollTo("review.top", anchor: .top)
            }
            .onChange(of: sentences) {
                session.reset()
                revealedID = nil
                editingSearch = false
                query = ""
                offset = 0
                proxy.scrollTo("review.top", anchor: .top)
            }
        }
        .foregroundStyle(SpeaklyWeb.ink).speaklyPage()
        .navigationTitle(t("Ôn tập", "Review")).navigationBarTitleDisplayMode(.inline)
        .onChange(of: query) { _, text in
            if text.count > 240 { query = String(text.prefix(240)) }
            offset = 0
        }
        .onChange(of: model.page?.searchIdentity) { _, _ in offset = 0 }
        .onChange(of: presented != nil, initial: true) { _, active in
            if active { dictation?.stop() }  // Editing a card opens over a spoken answer.
            onEditing(active)
        }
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
            if state == .background { revealedID = nil }
        }
        .onDisappear { revealedID = nil }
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
                                .background(SpeaklyWeb.brandFill, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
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
                .background(SpeaklyWeb.accentSoft, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous).strokeBorder(SpeaklyWeb.accentLine) }
                .accessibilityHidden(true)
            SpeaklyDisplay(t("Chưa có câu nào được lưu", "No saved sentences yet"), style: .title2)
                .accessibilityIdentifier("review.empty")
            Text(t("Nhấn “Lưu câu” trong bài luyện nói để thêm câu vào danh sách ôn tập.",
                   "Save a sentence in Speaking to add it to your review list."))
                .font(.subheadline).foregroundStyle(SpeaklyWeb.muted).lineSpacing(3)
            backupLink.padding(.top, 6)
        }
        .padding(.horizontal, 20).padding(.vertical, 24)
        .frame(maxWidth: .infinity, minHeight: 230)
        .multilineTextAlignment(.center)
        .background(SpeaklyWeb.surface, in: RoundedRectangle(cornerRadius: SpeaklyWeb.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: SpeaklyWeb.cardRadius, style: .continuous)
                .strokeBorder(SpeaklyWeb.line).allowsHitTesting(false)
        }
    }

    private func reviewQueue(_ page: ReviewPage) -> some View {
        TimelineView(.periodic(from: Date(), by: 60)) { context in
            let queue = page.queue(kind, deck: scope)
            let available = sentences ? page.sentences : page.flashcards
            let resolved = session.currentCard(in: queue, available: available, now: context.date)
            let due = resolved.summary
            let activeCard = resolved.card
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
                    .onChange(of: scope) { _, _ in session.reset(); revealedID = nil }
                }
                Label(t("\(due.total) mục cần ôn", "\(due.total) to review"), systemImage: "clock")
                    .font(.system(.caption, design: .monospaced, weight: .medium))
                    .foregroundStyle(SpeaklyWeb.accentDark)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(SpeaklyWeb.accentSoft, in: RoundedRectangle(cornerRadius: 6))
                if let card = activeCard {
                    if sentences {
                        study(card, page: page)
                    } else {
                        let newCount = due.newCount
                        Text(t("\(newCount) thẻ mới · \(due.total - newCount) thẻ đến hạn",
                               "\(newCount) new · \(due.total - newCount) due"))
                            .font(.caption)
                        RecallCardView(card: card, english: english, reverse: $reverse, recall: $recall,
                                       makeAudio: makeAudio, dictation: dictation) {
                            ViewThatFits(in: .horizontal) {
                                HStack { grades(card.id, page: page) }
                                VStack(alignment: .leading) { grades(card.id, page: page) }
                            }
                            .buttonStyle(SpeaklySecondaryButtonStyle())
                            .controlSize(.large)
                        }
                        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        .background(SpeaklyWeb.surfaceMuted,
                                    in: RoundedRectangle(cornerRadius: SpeaklyWeb.cardRadius, style: .continuous))
                        .disabled(model.saving)
                        .id(card.id)
                        Button(t("Bỏ qua lượt này", "Skip for this session")) {
                            session.skip(card.id)
                            revealedID = nil
                        }
                        .disabled(model.saving)
                        .accessibilityIdentifier("review.skip")
                    }
                    original(card, page: page)
                } else {
                    if session.gradedCount > 0 {
                        sessionRecap
                    }
                    Text(t("Bạn đã ôn hết lượt này.", "You’re all caught up."))
                        .accessibilityIdentifier("review.caughtUp")
                    if !sentences && !session.skipped.isEmpty {
                        Button(t("Ôn lại thẻ đã bỏ qua", "Show skipped cards again")) { session.clearSkipped() }
                            .accessibilityIdentifier("review.clearSkipped")
                    }
                }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).speaklyPanel()
            // Also after a reset that happens to leave the same card on top.
            .task(id: [activeCard?.id, session.activeCardID]) {
                session.pin(activeCard?.id)
            }
        }
    }

    private var sessionRecap: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(t("Tổng kết phiên ôn", "Session recap"), systemImage: "checkmark.seal.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(SpeaklyWeb.emerald)
            Text(t("Đã ôn \(session.gradedCount) lượt · nhớ được \(session.recalledCount)",
                   "\(session.gradedCount) reviewed · \(session.recalledCount) recalled"))
                .font(.callout)
            if let onOpenPractice {
                Button(t("Tiếp tục luyện nói", "Continue speaking"), action: onOpenPractice)
                    .buttonStyle(SpeaklySecondaryButtonStyle())
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SpeaklyWeb.emeraldSoft, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("review.sessionRecap")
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
        .background(SpeaklyWeb.surfaceMuted, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous).strokeBorder(SpeaklyWeb.lineStrong).allowsHitTesting(false) }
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
                .font(.caption).foregroundStyle(SpeaklyWeb.muted)
        }
    }

    private func study(_ card: ReviewCard, page: ReviewPage) -> some View {
        let translation = sentenceTranslation(card)
        return VStack(alignment: .leading, spacing: 12) {
            Text(translation ?? missingSentenceTranslation).font(.system(.title2, design: .serif))
                .accessibilityIdentifier("review.front")
            if revealedID == card.id {
                Text(card.front).font(.title3)
                    .accessibilityIdentifier("review.solution")
                if let example = card.example, !example.isEmpty {
                    Text(example).foregroundStyle(SpeaklyWeb.muted)
                }
                SavedSentenceSample(text: card.front, english: english, saving: model.saving, makeAudio: makeAudio)
                Text(t("Bạn nhớ câu này đến đâu?", "How well did you remember it?"))
                    .font(.callout)
                ViewThatFits(in: .horizontal) {
                    HStack { grades(card.id, page: page) }
                    VStack(alignment: .leading) { grades(card.id, page: page) }
                }
                .buttonStyle(SpeaklySecondaryButtonStyle())
                .controlSize(.large)
            } else {
                Text(translation == nil
                     ? t("Bạn vẫn có thể mở đáp án để nghe và luyện câu này.",
                         "You can still reveal the English to listen and practise.")
                     : t("Thử nói câu này bằng tiếng Anh trước khi xem đáp án.",
                         "Try saying the sentence in English before you reveal the answer."))
                    .font(.callout).foregroundStyle(SpeaklyWeb.muted)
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

    @ViewBuilder private func grades(_ id: String, page: ReviewPage) -> some View {
        let previous = page.intervals(kind)[id]
        grade(id, .again, t("Khó", "Again"), "again", previous: previous)
        grade(id, .good, t("Vừa", "Good"), "good", previous: previous)
        grade(id, .easy, t("Dễ", "Easy"), "easy", previous: previous)
    }

    private func grade(_ id: String, _ value: ReviewGrade, _ title: String, _ label: String,
                       previous: ReviewInterval?) -> some View {
        // Built from the same rule that schedules the card, so the promise and the result agree.
        let wait = waiting(try? ReviewInterval.next(kind, grade: value, previous: previous, nowMS: 0))
        return Button {
            model.change(.grade(kind, id, value, Date().timeIntervalSince1970 * 1_000)) {
                revealedID = nil
                session.recordGrade(value)
            }
        } label: {
            VStack(spacing: 1) {
                Text(title)
                Text(wait).font(.caption).foregroundStyle(SpeaklyWeb.muted)
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityLabel(title)
        .accessibilityValue(t("ôn lại sau \(wait)", "comes back in \(wait)"))
        .accessibilityIdentifier("review.grade." + label)
        .disabled(!model.canEdit)
    }

    private func waiting(_ next: ReviewInterval?) -> String {
        guard let days = next?.days else { return "" }
        if days == 0 { return t("10 phút", "10 min") }
        return t("\(days) ngày", days == 1 ? "1 day" : "\(days) days")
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
#endif
