#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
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
                onEditing: @escaping @MainActor (Bool) -> Void = { _ in }, showSavedSentences: Bool = false) {
        _sentences = State(initialValue: showSavedSentences)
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
            VStack(alignment: .leading, spacing: 3) {
                SpeaklyEyebrow(t("Ôn tập", "Review"))
                SpeaklyDisplay(t("Ôn tập", "Review"), style: .title)
                    .accessibilityIdentifier("review.home.title")
            }
            .padding(.vertical, 4).listRowBackground(SpeaklyWeb.canvas).listRowSeparator(.hidden)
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
                .listRowBackground(SpeaklyWeb.canvas).listRowSeparator(.hidden)
                .onChange(of: sentences) { revealedID = nil; query = ""; offset = 0 }

                TimelineView(.periodic(from: Date(), by: 60)) { context in
                    let due = page.queue(kind).summary(now: context.date)
                    VStack(alignment: .leading, spacing: 14) {
                        SpeaklyDisplay(sentences ? t("Ôn câu đã lưu", "Review saved sentences")
                                                : t("Ôn flashcard", "Flashcard review"), style: .title3)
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
                                    .buttonStyle(.bordered)
                                    .controlSize(.large)
                                }
                                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                                .background(SpeaklyWeb.surfaceMuted, in: RoundedRectangle(cornerRadius: 6))
                                .disabled(model.saving)
                                .id(card.id)
                            }
                            original(card, page: page)
                        } else {
                            if sentences && page.stars.isEmpty {
                                Image(systemName: "bookmark").font(.title2).foregroundStyle(SpeaklyWeb.accent)
                                    .accessibilityHidden(true)
                                Text(t("Chưa có câu nào được lưu", "No saved sentences yet"))
                                    .font(.headline)
                            }
                            Text(sentences && page.stars.isEmpty
                                 ? t("Bấm dấu trang trong Luyện nói để lưu câu.", "Bookmark a sentence in Practice.")
                                 : t("Bạn đã ôn hết lượt này.", "You’re all caught up."))
                                .accessibilityIdentifier("review.caughtUp")
                        }
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).speaklyPanel()
                }
                .listRowBackground(SpeaklyWeb.canvas).listRowSeparator(.hidden)
                if sentences && Set(page.stars).count > page.sentences.count {
                    Text(t("Một số câu chưa có trong kho này. Mã câu vẫn được giữ trong bản sao lưu.",
                           "Some lessons are unavailable. Their IDs are preserved in backups."))
                        .font(.footnote)
                }
                tools.listRowBackground(SpeaklyWeb.surface)
                collection(page).listRowBackground(SpeaklyWeb.surface)
            } else if model.issue == nil {
                ProgressView()
            }
        }
        .listStyle(.plain).speaklyPage()
        .searchable(text: $query, prompt: t("Tìm thẻ hoặc câu", "Find a card or sentence"))
        .scrollDismissesKeyboard(.immediately)
        .navigationTitle("").navigationBarTitleDisplayMode(.inline)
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
        .onDisappear { revealedID = nil }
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
                .buttonStyle(.bordered)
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
                Text(sentences ? card.front : card.back)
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
    private let openTopic: ((String) -> Void)?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.timeZone) private var timeZone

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
                                   "flame", SpeaklyWeb.gold, SpeaklyWeb.goldSoft, columns)
                            metric(total.formatted(), t("Lượt ghi âm", "Recordings"),
                                   "mic", SpeaklyWeb.accentDark, SpeaklyWeb.accentSoft, columns)
                            metric("\(known.count)/\(page.catalog.rows.count)", t("Câu đã luyện", "Sentences practised"),
                                   "checkmark.circle", SpeaklyWeb.emerald, SpeaklyWeb.emeraldSoft, columns)
                        }
                    }
                    topics(page, done: known)
                    VStack(alignment: .leading, spacing: 10) {
                        SpeaklyDisplay(t("Lịch sử luyện tập", "Practice history"), style: .title3)
                        detail(t("Câu đã luyện", "Sentences practised"), done.count)
                        detail(t("Ngày đã luyện", "Days practised"), page.stats.days.count)
                        detail(t("Câu đã lưu", "Bookmarked"), Set(page.stars).count)
                        detail(t("Thẻ tự tạo", "Your cards"), page.deck.cards.count)
                        Text(t("Tính cả lịch sử đã nhập. Với bài cà phê, hệ thống ghi nhận khi bạn ghi âm thành công.",
                               "Counts include imported history. New speaking entries count after a successful café recording."))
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

    private func metric(_ value: String, _ label: String, _ icon: String, _ tint: Color, _ fill: Color, _ columns: Int) -> some View {
        let layout = columns == 1 ? AnyLayout(HStackLayout(alignment: .center, spacing: 12))
                                  : AnyLayout(VStackLayout(alignment: .center, spacing: 7))
        return layout {
            Image(systemName: icon).font(.title3).foregroundStyle(tint)
                .frame(width: 38, height: 38).background(fill, in: RoundedRectangle(cornerRadius: 4))
                .accessibilityHidden(true)
            VStack(alignment: columns == 1 ? .leading : .center, spacing: 3) {
                Text(value).font(.system(.title2, design: .serif)).monospacedDigit()
                    .foregroundStyle(SpeaklyWeb.ink)
                Text(label).font(.footnote).foregroundStyle(SpeaklyWeb.muted)
            }
        }
        .multilineTextAlignment(columns == 1 ? .leading : .center).padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: columns == 1 ? .leading : .top)
        .speaklyPanel().accessibilityElement(children: .combine)
    }

    private func detail(_ label: String, _ value: Int) -> some View {
        LabeledContent(label) { Text("\(value)").monospacedDigit() }
    }

    private func topics(_ page: ReviewPage, done: Set<String>) -> some View {
        let groups = Dictionary(grouping: page.catalog.rows) { $0.source ?? "" }
        // The exported source order is the same as web TopicList, not alphabetic.
        let titles = page.catalog.rows.filter { $0.id.hasSuffix("-0") }.compactMap(\.source)
        return VStack(alignment: .leading, spacing: 10) {
            SpeaklyDisplay(t("Tiến độ theo chủ đề", "Progress by topic"), style: .title2)
            Text(t("Mỗi câu được tính khi bạn hoàn thành một bản ghi có âm thanh.",
                   "A sentence counts when you finish a recording with audio."))
                .font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
            ForEach(Array(titles.enumerated()), id: \.offset) { slot, title in
                if let cards = groups[title], let first = cards.first {
                    let count = cards.filter { done.contains($0.id) }.count
                    if let openTopic {
                        Button {
                            openTopic(cards.first(where: { !done.contains($0.id) })?.id ?? first.id)
                        } label: { topicLine(title, count, cards.count, slot, linked: true) }
                            .buttonStyle(.plain)
                            .accessibilityHint(t("Mở bài luyện theo chủ đề", "Open this topic"))
                            .accessibilityIdentifier("progress.topic." + first.id)
                    } else { topicLine(title, count, cards.count, slot, linked: false) }
                    if slot + 1 < titles.count { Divider() }
                }
            }
        }.padding(16).speaklyPanel()
    }

    private func topicLine(_ title: String, _ n: Int, _ total: Int, _ slot: Int, linked: Bool) -> some View {
        let icons = ["cup.and.saucer", "airplane", "briefcase", "cart", "fork.knife", "person.2",
                     "bus", "bed.double", "calendar", "cross.case", "books.vertical", "house"]
        let label = HomeTopicText.label(title, english: english)
        return HStack(spacing: 10) {
            Image(systemName: slot < icons.count ? icons[slot] : "text.bubble").foregroundStyle(SpeaklyWeb.accentDark)
                .frame(width: 36, height: 36)
                .background(SpeaklyWeb.accentSoft, in: RoundedRectangle(cornerRadius: 5))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                ViewThatFits(in: .horizontal) {
                    HStack { Text(label).fixedSize(); Spacer(); Text("\(n)/\(total)").fixedSize() }
                    VStack(alignment: .leading) { Text(label); Text("\(n)/\(total)") }
                }.font(.subheadline.weight(.medium))
                ProgressView(value: Double(n), total: Double(max(1, total))).tint(SpeaklyWeb.accent)
                    .accessibilityHidden(true)
            }
            if linked { Image(systemName: "chevron.right").font(.caption).foregroundStyle(SpeaklyWeb.muted).accessibilityHidden(true) }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label).accessibilityValue("\(n) / \(total)")
    }
}
#endif
