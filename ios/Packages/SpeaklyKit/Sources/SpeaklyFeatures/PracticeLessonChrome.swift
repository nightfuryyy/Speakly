#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// A request to open an existing native destination, not a provider/recording action.
public enum PracticeShortcut: String, CaseIterable, Hashable, Sendable {
    case pronunciation, words, rhythm, studio, topics, youtube, saved
}

struct PracticePageHeader: View {
    let english: Bool
    let onShortcut: (@MainActor (PracticeShortcut) -> Void)?
    @Environment(\.dynamicTypeSize) private var type
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    @State private var toolsExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            SpeaklyDisplay(t("Luyện phát âm", "Pronunciation practice"), style: .title)
                .accessibilityIdentifier("today.heading")
            if let onShortcut {
                if type.isAccessibilitySize {
                    // At AX sizes seven giant controls would push the lesson several screens
                    // down. Leave them discoverable in one explicit expandable group.
                    lessonIntro
                    Button {
                        toolsExpanded.toggle()
                    } label: {
                        Label(t("Công cụ luyện tập", "Practice tools"),
                              systemImage: toolsExpanded ? "chevron.up" : "chevron.down")
                    }
                    .buttonStyle(SpeaklySecondaryButtonStyle())
                    .accessibilityValue(toolsExpanded ? t("Đã mở", "Expanded") : t("Đã thu", "Collapsed"))
                    .accessibilityIdentifier("today.shortcuts.disclosure")
                    if toolsExpanded {
                        actions([.pronunciation, .words, .rhythm], onShortcut, skills: true)
                        actions([.studio, .topics, .youtube, .saved], onShortcut, skills: false)
                    }
                } else {
                    actions([.pronunciation, .words, .rhythm], onShortcut, skills: true)
                    lessonIntro
                    actions([.studio, .topics, .youtube, .saved], onShortcut, skills: false)
                }
            } else {
                lessonIntro
            }
        }
    }

    private var lessonIntro: some View {
        Text(t("Nghe và ghi âm ngay, không cần cài đặt AI.", "Listen and record without setting up AI."))
            .font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
    }

    private func actions(_ items: [PracticeShortcut], _ open: @escaping @MainActor (PracticeShortcut) -> Void,
                         skills: Bool) -> some View {
        PracticeShortcutGrid(maxColumns: items.count, large: type > .large, accessibility: type.isAccessibilitySize) {
            ForEach(items, id: \.self) { item in
                Button { open(item) } label: {
                    HStack(spacing: 3) {
                        if item == .youtube && type <= .large {
                            Image(systemName: "play.rectangle.fill").foregroundStyle(SpeaklyWeb.brandFill)
                                .accessibilityHidden(true)
                        }
                        Text(shortcutTitle(item))
                    }
                    .font(.footnote.weight(skills || item == .studio ? .semibold : .medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 3)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(item == .studio ? SpeaklyWeb.accentSoft : SpeaklyWeb.surface,
                                in: RoundedRectangle(cornerRadius: 4))
                    .overlay {
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(skills ? SpeaklyWeb.accentLine : SpeaklyWeb.lineStrong)
                            .allowsHitTesting(false)
                    }
                }
                .buttonStyle(.plain)
                .foregroundStyle(skills || item == .studio ? SpeaklyWeb.accentDark : SpeaklyWeb.ink)
                .accessibilityIdentifier("today.shortcuts.\(item.rawValue)")
            }
        }
    }

    private func shortcutTitle(_ item: PracticeShortcut) -> String {
        switch item {
        case .pronunciation: t("Luyện IPA", "Practice IPA")
        case .words: t("Từ dễ nhầm", "Tricky words")
        case .rhythm: t("Nhịp và âm", "Rhythm and sounds")
        case .studio: t("Tạo bài luyện với AI", "Create with AI")
        case .topics: t("Chọn chủ đề", "Choose topic")
        case .youtube: "YouTube"
        case .saved: t("Câu đã lưu", "Saved sentences")
        }
    }
}

/// Four real actions fit one row at normal phone widths, two below 322 pt available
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
    @Environment(\.dynamicTypeSize) private var type
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    @Environment(\.horizontalSizeClass) private var horizontal

    var body: some View {
        let position = practice.index + 1
        let count = practice.lesson.lines.count
        let showArt = type <= .large && practice.lesson.id == "topic:topic-0"
        let level = practice.lesson.level == "A1"
            ? practice.lesson.level + " · " + t("Cơ bản", "Beginner").uppercased() : practice.lesson.level
        HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 5) {
                let layout = type.isAccessibilitySize || (english && showArt)
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
                    : AnyLayout(HStackLayout(spacing: 8))
                layout {
                    HStack(spacing: 4) {
                        Image(systemName: "chart.bar.fill").foregroundStyle(SpeaklyWeb.nightMuted)
                            .accessibilityHidden(true)
                        Text(level)
                    }
                    .font(.system(.caption2, design: .monospaced, weight: .semibold))
                    .foregroundStyle(SpeaklyWeb.nightInk)
                    .padding(.horizontal, 6).padding(.vertical, 4)
                    .background(SpeaklyWeb.night, in: RoundedRectangle(cornerRadius: 3))
                    Text(t("Câu \(position)/\(count)", "Sentence \(position) of \(count)"))
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundStyle(SpeaklyWeb.muted)
                        .accessibilityIdentifier("lesson.counter")
                }
                SpeaklyDisplay(english ? practice.lesson.titleEN : practice.lesson.titleVI, style: .title2)
                    .accessibilityIdentifier("today.lesson.title")
                if horizontal == .regular && !type.isAccessibilitySize {
                    HStack(spacing: 3) {
                        ForEach(0..<count, id: \.self) { i in
                            Capsule().fill(i < position ? SpeaklyWeb.accent : SpeaklyWeb.lineStrong)
                                .frame(width: 11, height: 3)
                        }
                    }.accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showArt {
                // Reserve the image column; it never sits behind dynamic text.
                Color.clear.frame(width: horizontal == .regular ? 150 : 100, height: 1)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(alignment: .trailing) {
            if showArt {
                GeometryReader { proxy in
                    Image(decorative: "SpeaklyCafeHero", bundle: .main)
                        .resizable().aspectRatio(contentMode: .fill)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .trailing)
                        .clipped()
                        .mask(LinearGradient(colors: [.clear, .black, .black],
                                             startPoint: .leading, endPoint: .trailing))
                        .opacity(0.72)
                }
                .frame(width: horizontal == .regular ? 164 : 114)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
            }
        }
        .background(SpeaklyWeb.surfaceMuted)
    }

}

struct PracticeStepStrip: View {
    let step: Step
    let english: Bool
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        let labels = english ? ["Listen", "Speak", "Listen back"] : ["Nghe mẫu", "Nói theo", "Nghe lại"]
        let active = step == .listen ? 0 : (step == .speak ? 1 : 2)
        let layout = type.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 10))
        layout {
            ForEach(labels.indices, id: \.self) { i in
                let current = active == i
                HStack(spacing: 4) {
                    Text("\(i + 1)")
                        .font(.caption2.weight(.semibold))
                        .padding(5).frame(minWidth: 20)
                        .background(current ? SpeaklyWeb.brandFill : SpeaklyWeb.surfaceMuted, in: Circle())
                        .foregroundStyle(current ? SpeaklyWeb.nightInk : SpeaklyWeb.muted)
                    Text(labels[i]).font(.footnote.weight(current ? .semibold : .regular))
                        .foregroundStyle(current ? SpeaklyWeb.accentDark : SpeaklyWeb.muted)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(english ? "Step \(active + 1) of 3: \(labels[active])" : "Bước \(active + 1) trên 3: \(labels[active])")
        .accessibilityIdentifier("today.steps")
    }
}

/// Decorative wave from the web recorder. It is not a measured live input level.
struct PracticeWave: View {
    let recording: Bool
    let reversed: Bool
    private let heights: [CGFloat] = [4, 11, 7, 18, 12, 23, 15, 29, 20, 36, 15, 26]

    var body: some View {
        HStack(spacing: 2.5) {
            ForEach(heights.indices, id: \.self) { i in
                Capsule().fill(recording ? SpeaklyWeb.accent : SpeaklyWeb.muted)
                    .opacity(0.25 + Double(i) * 0.045)
                    .frame(width: 2.5, height: heights[i])
            }
        }
        .scaleEffect(x: reversed ? -1 : 1, y: 1)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}
#endif
