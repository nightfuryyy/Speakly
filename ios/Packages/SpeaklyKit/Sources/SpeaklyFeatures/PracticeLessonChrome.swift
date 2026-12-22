#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// A request to open an existing native destination, not a provider/recording action.
public enum PracticeShortcut: String, CaseIterable, Hashable, Sendable {
    case pronunciation, words, rhythm, studio, topics, youtube, saved
    /// Offered on the end-of-lesson card and to newcomers.
    case nextTopic, fiveMinute
}

/// First-run state for Today: hints stay until the first successful recording.
/// UI tests always start as newcomers so one test's take never changes another's screen.
public enum PracticeOnboarding {
    public static let key = "speakly.today.practiced"
    public static func done(_ stored: Bool) -> Bool {
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("-uiTesting") ? arguments.contains("-returningLearner") : stored
    }
}

struct PracticePageHeader: View {
    let english: Bool
    let widePhone: Bool
    let onShortcut: (@MainActor (PracticeShortcut) -> Void)?
    var compact = false
    var newcomer = false
    @Environment(\.dynamicTypeSize) private var type
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    @State private var toolsExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: widePhone ? 5 : 3) {
            SpeaklyDisplay(t("Luyện nói hôm nay", "Today’s speaking"), style: compact ? .headline : .largeTitle)
                .accessibilityIdentifier("today.heading")
            if newcomer || onShortcut == nil { lessonIntro }
            if let onShortcut {
                // The three sound drills stay one tap away on a single row. Studio, YouTube
                // and saved sentences sit behind Tools so the recorder stays in view.
                actions([.pronunciation, .words, .rhythm], onShortcut, skills: true)
                ViewThatFits(in: .horizontal) {
                    HStack { topicButton(onShortcut); toolsButton; if newcomer { fiveMinuteButton(onShortcut) } }
                    VStack(alignment: .leading) {
                        topicButton(onShortcut); toolsButton
                        if newcomer { fiveMinuteButton(onShortcut) }
                    }
                }
                if toolsExpanded {
                    actions([.studio, .youtube, .saved], onShortcut, skills: false)
                }
            }
        }
    }

    private func topicButton(_ open: @escaping @MainActor (PracticeShortcut) -> Void) -> some View {
        Button { open(.topics) } label: {
            Label(t("Chọn chủ đề", "Choose topic"), systemImage: "list.bullet")
        }
        .buttonStyle(SpeaklyLinkButtonStyle())
        .accessibilityIdentifier("today.shortcuts.topics")
    }

    private func fiveMinuteButton(_ open: @escaping @MainActor (PracticeShortcut) -> Void) -> some View {
        Button { open(.fiveMinute) } label: {
            Label(t("Luyện 5 phút", "5-minute practice"), systemImage: "timer")
        }
        .buttonStyle(SpeaklyLinkButtonStyle())
        .accessibilityIdentifier("today.shortcuts.fiveMinute")
    }

    private var toolsButton: some View {
        Button { toolsExpanded.toggle() } label: {
            Label(t("Công cụ", "Tools"), systemImage: toolsExpanded ? "chevron.up" : "chevron.down")
        }
        .buttonStyle(SpeaklyLinkButtonStyle())
        .accessibilityValue(toolsExpanded ? t("Đã mở", "Expanded") : t("Đã thu", "Collapsed"))
        .accessibilityIdentifier("today.shortcuts.disclosure")
    }

    private var lessonIntro: some View {
        Text(t("Nghe và ghi âm ngay, không cần cài đặt AI.", "Listen and record without setting up AI."))
            .font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
            .padding(.top, 2).padding(.bottom, 4)
    }

    private func actions(_ items: [PracticeShortcut], _ open: @escaping @MainActor (PracticeShortcut) -> Void,
                         skills: Bool) -> some View {
        PracticeShortcutGrid(maxColumns: items.count, large: type > .large, accessibility: type.isAccessibilitySize) {
            ForEach(items, id: \.self) { item in
                Button { open(item) } label: {
                    HStack(spacing: 4) {
                        if item == .youtube && type <= .large {
                            Image(systemName: "play.rectangle.fill").foregroundStyle(SpeaklyWeb.brandFill)
                                .accessibilityHidden(true)
                        } else if widePhone && type <= .large && (item == .topics || item == .saved) {
                            Image(systemName: item == .topics ? "list.bullet" : "bookmark")
                                .accessibilityHidden(true)
                        }
                        Text(shortcutTitle(item, featuredLineBreak: type <= .large && !type.isAccessibilitySize))
                    }
                    .font(.footnote.weight(skills || item == .studio ? .semibold : .medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 3).padding(.vertical, 4)
                    .frame(maxWidth: .infinity, minHeight: skills ? 36 : (widePhone ? 48 : 44))
                    .background(item == .studio ? SpeaklyWeb.accentSoft : SpeaklyWeb.surface,
                                in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous)
                            .strokeBorder(skills ? SpeaklyWeb.accentLine : SpeaklyWeb.lineStrong)
                            .allowsHitTesting(false)
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(skills || item == .studio ? SpeaklyWeb.accentDark : SpeaklyWeb.ink)
                .accessibilityLabel(shortcutTitle(item))
                .accessibilityIdentifier("today.shortcuts.\(item.rawValue)")
            }
        }
    }

    private func shortcutTitle(_ item: PracticeShortcut, featuredLineBreak: Bool = false) -> String {
        switch item {
        case .pronunciation: t("Luyện IPA", "Practice IPA")
        case .words: t("Từ dễ nhầm", "Tricky words")
        case .rhythm: t("Nhịp và âm", "Rhythm and sounds")
        case .studio: featuredLineBreak ? t("Tạo bài\nluyện với AI", "Create with\nAI") : t("Tạo bài luyện với AI", "Create with AI")
        case .topics: t("Chọn chủ đề", "Choose topic")
        case .youtube: "YouTube"
        case .saved: t("Câu đã lưu", "Saved sentences")
        case .nextTopic: t("Chủ đề tiếp theo", "Next topic")
        case .fiveMinute: t("Luyện 5 phút", "5-minute practice")
        }
    }
}

/// Canonical action rows fit normal phone widths, two below 322 pt available
/// or with larger type, and one at accessibility sizes. Rows grow to the tallest label.
private struct PracticeShortcutGrid: Layout {
    let maxColumns: Int
    let large: Bool
    let accessibility: Bool
    private var gap: CGFloat { 6 }

    private func metrics(_ width: CGFloat, _ views: Subviews) -> (columns: Int, cell: CGFloat, heights: [CGFloat]) {
        let compact = maxColumns == 3 ? width < 275 : width < 322
        let n = accessibility || width < 190 ? 1 : (large || compact ? 2 : maxColumns)
        let cell = max(0, (width - gap * CGFloat(n - 1)) / CGFloat(n))
        var heights: [CGFloat] = []
        for (i, view) in views.enumerated() {
            if i % n == 0 { heights.append(44) }
            heights[i / n] = max(heights[i / n], view.sizeThatFits(.init(width: cell, height: nil)).height)
        }
        return (n, cell, heights)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        // SwiftUI can probe a layout with an unspecified or infinite width before placement.
        let offered = proposal.width ?? 360
        let width = offered.isFinite ? max(0, offered) : 360
        let rows = metrics(width, subviews).heights
        return CGSize(width: width, height: rows.reduce(0, +) + gap * CGFloat(max(rows.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (columns, cell, heights) = metrics(bounds.width, subviews)
        var y = bounds.minY
        for (i, view) in subviews.enumerated() {
            let col = i % columns
            if i > 0 && col == 0 { y += heights[i / columns - 1] + gap }
            view.place(at: CGPoint(x: bounds.minX + CGFloat(col) * (cell + gap), y: y), anchor: .topLeading,
                       proposal: .init(width: cell, height: heights[i / columns]))
        }
    }
}

struct PracticeLessonBanner: View {
    let practice: Practice
    let english: Bool
    let compact: Bool
    @Environment(\.dynamicTypeSize) private var type
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    @Environment(\.horizontalSizeClass) private var horizontal

    var body: some View {
        let position = practice.index + 1
        let count = practice.lesson.lines.count
        let showArt = type <= .large && practice.lesson.id == "topic:topic-0"
        let artWidth: CGFloat = compact ? 101 : horizontal == .regular ? 160 : 141
        let level = practice.lesson.level == "A1"
            ? practice.lesson.level + " · " + t("Cơ bản", "Beginner").uppercased() : practice.lesson.level
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: compact ? 3 : 6) {
                if compact && !type.isAccessibilitySize {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 9) { badge(level); counter(position, count) }
                        VStack(alignment: .leading, spacing: 4) { badge(level); counter(position, count) }
                    }
                    title
                } else {
                    badge(level)
                    title
                    let alignment = type.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading, spacing: 7))
                        : AnyLayout(HStackLayout(spacing: 8))
                    alignment {
                        counter(position, count)
                        if !type.isAccessibilitySize {
                            HStack(spacing: 2) {
                                ForEach(0..<count, id: \.self) { i in
                                    Capsule().fill(i < position ? SpeaklyWeb.accent : SpeaklyWeb.lineStrong)
                                        .frame(width: 8, height: 3)
                                }
                            }.accessibilityHidden(true)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showArt {
                // Match the website's trailing fade while reserving independent space for text.
                Color.clear.frame(width: artWidth - 18, height: 1)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, compact ? 5 : 12)
        .frame(minHeight: compact ? 64 : 104)
        .background(alignment: .trailing) {
            if showArt {
                Color.clear
                    .frame(width: artWidth)
                    .overlay(alignment: .trailing) {
                        Image(decorative: "SpeaklyCafeHero", bundle: .main)
                            .resizable().scaledToFill()
                    }
                    .clipped()
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0.04),
                                                 .init(color: .black, location: 0.48),
                                                 .init(color: .black, location: 1)],
                                         startPoint: .leading, endPoint: .trailing))
                    .opacity(0.76)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            }
        }
        .background(SpeaklyWeb.surfaceMuted)
    }

    private var title: some View {
        SpeaklyDisplay(english ? practice.lesson.titleEN : practice.lesson.titleVI, style: .title2)
            .accessibilityIdentifier("today.lesson.title")
    }

    private func counter(_ index: Int, _ total: Int) -> some View {
        Text(t("Câu \(index)/\(total)", "Sentence \(index) of \(total)"))
            .font(.system(.caption2, design: .monospaced))
            .foregroundStyle(SpeaklyWeb.muted)
            .accessibilityIdentifier("lesson.counter")
    }

    private func badge(_ level: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "chart.bar.fill").foregroundStyle(Color(red: 0.91, green: 0.72, blue: 0.54))
                .accessibilityHidden(true)
            Text(level)
        }
        .font(.system(.caption2, design: .monospaced, weight: .semibold))
        .tracking(0.5)
        .foregroundStyle(SpeaklyWeb.nightInk)
        .padding(.horizontal, 7).padding(.vertical, 5)
        .background(SpeaklyWeb.night, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

/// Like the web: newcomers see the full strip. After a first recording, each new sentence
/// starts compact, and "?" opens it again. The choice is remembered.
struct PracticeStepStrip: View {
    let step: Step
    let english: Bool
    let returning: Bool
    @Binding var stored: Bool
    @State private var collapsed: Bool
    @Environment(\.dynamicTypeSize) private var type

    init(step: Step, english: Bool, returning: Bool, stored: Binding<Bool>) {
        self.step = step
        self.english = english
        self.returning = returning
        _stored = stored
        _collapsed = State(initialValue: returning && stored.wrappedValue)
    }

    var body: some View {
        HStack(alignment: .center, spacing: 6) {
            strip.frame(maxWidth: .infinity)
            if returning {
                Button {
                    collapsed.toggle()
                    stored = collapsed
                } label: {
                    Image(systemName: collapsed ? "questionmark.circle" : "chevron.up")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(SpeaklyWeb.accentDark)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(collapsed ? (english ? "Show practice steps" : "Mở hướng dẫn luyện nói")
                                              : (english ? "Hide practice steps" : "Thu gọn hướng dẫn luyện nói"))
                .accessibilityIdentifier("today.steps.toggle")
            }
        }
    }

    private var strip: some View {
        let labels = english ? ["Listen", "Speak", "Listen back"] : ["Nghe mẫu", "Nói theo", "Nghe lại"]
        let active = step == .listen ? 0 : (step == .speak ? 1 : 2)
        let layout = type >= .xxLarge && !collapsed
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            ForEach(labels.indices, id: \.self) { i in
                let current = active == i
                HStack(spacing: 4) {
                    Text("\(i + 1)")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 4).frame(minWidth: 20, minHeight: 20)
                        .background(current ? SpeaklyWeb.brandFill : SpeaklyWeb.surfaceMuted, in: Circle())
                        .foregroundStyle(current ? SpeaklyWeb.nightInk : SpeaklyWeb.muted)
                    if !collapsed {
                        Text(labels[i]).font(.footnote.weight(current ? .semibold : .regular))
                            .foregroundStyle(current ? SpeaklyWeb.accentDark : SpeaklyWeb.muted)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(english ? "Step \(active + 1) of 3: \(labels[active])" : "Bước \(active + 1) trên 3: \(labels[active])")
        .accessibilityIdentifier("today.steps")
    }
}

/// The web recorder's wave, driven by the microphone while recording. It reads the level itself
/// so that only these bars redraw, not the whole page.
struct PracticeWave: View {
    let model: PracticeModel
    let reversed: Bool
    let compact: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let heights: [CGFloat] = [3, 6, 10, 15, 21, 30, 23, 41, 31, 22, 29, 16, 20, 11, 6, 4]

    var body: some View {
        let recording = model.mode == .recording
        // At rest the bars are low and still. Speech raises them; silence visibly flattens them.
        let level = MicLevel.display(model.inputLevel)
        // Reduce Motion: three calm steps that still show whether the microphone hears anything.
        let scale = !recording ? 0.45 : 0.12 + 0.88 * (reduceMotion ? (level * 2).rounded() / 2 : level)
        HStack(spacing: compact ? 1.5 : 2.3) {
            ForEach(heights.indices, id: \.self) { i in
                Capsule().fill(recording ? SpeaklyWeb.accent : SpeaklyWeb.muted)
                    .opacity(recording ? 0.35 + Double(i) * 0.035 : 0.15 + Double(i) * 0.024)
                    .frame(width: compact ? 2 : 3, height: max(3, heights[i] * scale * (compact ? 0.68 : 1)))
            }
        }
        .frame(height: compact ? 28 : 41)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: scale)
        .scaleEffect(x: reversed ? -1 : 1, y: 1)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
#endif
