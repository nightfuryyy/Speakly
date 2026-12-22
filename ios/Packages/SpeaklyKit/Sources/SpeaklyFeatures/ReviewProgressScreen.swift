#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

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
                            metric(total.formatted(), t("Lượt luyện nói", "Speaking turns"),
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
        .navigationTitle(t("Tiến độ", "Progress"))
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
                .frame(width: 38, height: 38).background(fill, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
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
            Text(t("Câu được đánh dấu khi bạn ghi âm xong câu đó.",
                   "A sentence is marked once you record it."))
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
