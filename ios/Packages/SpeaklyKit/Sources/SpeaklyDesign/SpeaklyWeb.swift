#if os(iOS)
import CoreText
import SwiftUI
import UIKit

/// Visual vocabulary shared with Speakly's mobile site (src/style.css, today.css and guide.css).
/// Fixed dark lesson artwork remains dark. Editorial surfaces, text and borders adapt to
/// the system appearance and Increase Contrast without changing the shape of a page.
public enum SpeaklyWeb {
    private static func paint(_ light: UInt32, _ dark: UInt32,
                              highLight: UInt32? = nil, highDark: UInt32? = nil) -> Color {
        Color(uiColor: UIColor { trait in
            let high = trait.accessibilityContrast == .high
            let rgb = trait.userInterfaceStyle == .dark ? (high ? highDark ?? dark : dark)
                                                        : (high ? highLight ?? light : light)
            return UIColor(red: CGFloat((rgb >> 16) & 255) / 255,
                           green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        })
    }

    public static let canvas = paint(0xF8F6F1, 0x1D1E1B)
    public static let surface = paint(0xFDFCF9, 0x282925)
    public static let surfaceMuted = paint(0xEFEDE6, 0x33342F)
    public static let ink = paint(0x282820, 0xF6F2E9, highLight: 0x171812, highDark: 0xFFFFFF)
    public static let bodyText = paint(0x615E52, 0xD0CDC1, highLight: 0x38372F, highDark: 0xE8E4D7)
    public static let muted = paint(0x666458, 0xC4C1B4, highLight: 0x47463C, highDark: 0xE2DED1)
    public static let line = paint(0xDFDDD4, 0x47483F, highLight: 0x777669, highDark: 0x989A8D)
    public static let lineStrong = paint(0xC8C6BB, 0x65675B, highLight: 0x656456, highDark: 0xB4B5AA)
    public static let accent = paint(0xAB432D, 0xF39E86, highLight: 0x893423, highDark: 0xFFBDA9)
    public static let accentDark = paint(0x893423, 0xFFC0A7)
    public static let accentSoft = paint(0xF2E5DE, 0x47312A)
    public static let accentLine = paint(0xDFC2B5, 0x815543, highLight: 0xA76955, highDark: 0xD59D85)
    // Slightly darker than the web amber so small gold-on-stone labels also clear 4.5:1.
    public static let gold = paint(0x925A12, 0xE8B56F)
    public static let goldSoft = paint(0xF1E9DC, 0x403729)
    public static let emerald = paint(0x1F7A58, 0x8BD8B6)
    public static let emeraldSoft = paint(0xE6F2EC, 0x233A2E)
    public static let danger = paint(0xB42318, 0xFFA692)
    public static let dangerSoft = paint(0xFBEAE8, 0x492823)

    /// The dark feature card and the site's logo are not semantic backgrounds.
    public static let night = paint(0x20211E, 0x20211E)
    public static let nightInk = paint(0xFFF8EE, 0xFFF8EE)
    public static let nightMuted = paint(0xDED9CE, 0xDED9CE)
    public static let brandFill = paint(0xAB432D, 0xAB432D, highLight: 0x893423, highDark: 0x893423)
    public static let cardRadius: CGFloat = 6
    public static let controlRadius: CGFloat = 4

    /// From the deployed mobile web CSS, expressed in iOS layout points.
    public static let webPageMargin: CGFloat = 0.035
    public static let compactGuideLimit: CGFloat = 400
    public static let webDockHeight: CGFloat = 61
    public static func guideWidth(for viewport: CGFloat) -> CGFloat { viewport <= 420 ? 80 : 96 }

    @MainActor public static let readingFont = WebTypeface.font(.newsreader, size: 23, relativeTo: .title2)
    @MainActor public static let lessonFont = WebTypeface.font(.geist, size: 16, relativeTo: .body)
    @MainActor public static let stepFont = WebTypeface.font(.mono, size: 13, relativeTo: .footnote, weight: .medium)

    @MainActor public static var headerLabel: Font {
        WebTypeface.font(.geist, size: 13, relativeTo: .footnote, weight: .medium)
    }

    @MainActor public static var guideLabel: Font {
        WebTypeface.font(.geist, size: 12, relativeTo: .caption, weight: .semibold)
    }

    @MainActor public static var wordmarkFont: Font {
        WebTypeface.font(.geist, size: 16.5, relativeTo: .headline, weight: .semibold)
    }

    @MainActor public static func contextLabel(selected: Bool = false) -> Font {
        WebTypeface.font(.geist, size: 14, relativeTo: .subheadline, weight: selected ? .semibold : .regular)
    }
}

/// Register only on this process, from this Swift package's offline resources. No
/// installed/system font changes or runtime downloads. Use the system fallback if
/// a copied font is missing or cannot be registered on the running iOS version.
@MainActor private enum WebTypeface: String, CaseIterable {
    case geist = "Geist", mono = "GeistMono", newsreader = "Newsreader"

    private var postScript: String {
        switch self {
        case .geist: "Geist-Regular"
        case .mono: "GeistMono-Regular"
        case .newsreader: "Newsreader16pt-Regular"
        }
    }

    private var fallback: Font.Design {
        switch self {
        case .geist: .default
        case .mono: .monospaced
        case .newsreader: .serif
        }
    }

    private static let available: Set<WebTypeface> = Set(allCases.filter { face in
        guard let url = Bundle.module.url(forResource: face.rawValue, withExtension: "ttf",
                                          subdirectory: "Typography") else { return false }
        _ = CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        // Registration may report an existing face. Check the actual PostScript name.
        return UIFont(name: face.postScript, size: 14)?.fontName == face.postScript
    })

    static func font(_ face: Self, size: CGFloat, relativeTo style: Font.TextStyle,
                     weight: Font.Weight = .regular, fallbackSize: CGFloat? = nil) -> Font {
        if available.contains(face) {
            // Let SwiftUI scale and shape Vietnamese/English at the system text size.
            return .custom(face.postScript, size: size, relativeTo: style).weight(weight)
        }
        if let fallbackSize { return .system(size: fallbackSize, weight: weight, design: face.fallback) }
        return .system(style, design: face.fallback, weight: weight)
    }
}

/// Keep native row virtualization, picker navigation, swipe actions and keyboard handling.
/// Row paint belongs on the content inside List/Form, not on the enclosing navigation stack.
public struct SpeaklyList<Rows: View>: View {
    private let rows: Rows
    public init(@ViewBuilder content: () -> Rows) { rows = content() }

    public var body: some View {
        List { rows.listRowBackground(SpeaklyWeb.surface) }
            .listStyle(.insetGrouped)
            .speaklyRows()
    }
}

public struct SpeaklyForm<Rows: View>: View {
    private let rows: Rows
    public init(@ViewBuilder content: () -> Rows) { rows = content() }

    public var body: some View {
        Form { rows.listRowBackground(SpeaklyWeb.surface) }
            .speaklyRows()
    }
}

private extension View {
    func speaklyRows() -> some View {
        listSectionSpacing(.custom(16))
            .environment(\.defaultMinListRowHeight, 48)
            .speaklyStudyPage()
    }
}

public extension View {
    func speaklyStudyPage() -> some View {
        speaklyPage()
            .font(SpeaklyWeb.lessonFont)
            .toolbarBackground(SpeaklyWeb.canvas, for: .navigationBar)
    }

    /// The same reading surface for prompts and results, including large text.
    func speaklyStudyCard(alignment: Alignment = .leading) -> some View {
        frame(maxWidth: .infinity, alignment: alignment)
            .padding(16)
            .speaklyPanel()
    }

    /// Standalone states lack the full-size scroll container of a loaded page.
    func speaklyStatePage() -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .speaklyStudyPage()
    }

    func speaklyInput() -> some View {
        textFieldStyle(.plain)
            .font(SpeaklyWeb.lessonFont)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .frame(minHeight: 46, alignment: .leading)
            .background(SpeaklyWeb.surface)
            .overlay {
                RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius)
                    .strokeBorder(SpeaklyWeb.lineStrong).allowsHitTesting(false)
            }
    }

    func speaklyStep() -> some View {
        font(SpeaklyWeb.stepFont)
            .foregroundStyle(SpeaklyWeb.accentDark)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Surface only. Callers own padding so control hit targets and full-bleed artwork stay intact.
    func speaklyPanel() -> some View {
        let shape = RoundedRectangle(cornerRadius: SpeaklyWeb.cardRadius, style: .continuous)
        return background(SpeaklyWeb.surface, in: shape)
            .overlay { shape.strokeBorder(SpeaklyWeb.line, lineWidth: 1).allowsHitTesting(false) }
    }

    /// Paint only *behind* the safe areas; never extend controls beneath the status bar,
    /// keyboard, tab bar or home indicator.
    func speaklyPage() -> some View {
        scrollContentBackground(.hidden)
            .background(SpeaklyWeb.canvas.ignoresSafeArea(.container))
            .tint(SpeaklyWeb.accent)
    }
}

/// A layout-neutral leaf for a viewport-sized view's background. Report size
/// on a subsequent main-actor turn; never invalidate SwiftUI in UIKit layout.
public struct SpeaklyViewportSensor: UIViewRepresentable {
    private let onResize: @MainActor (CGSize) -> Void

    public init(onResize: @escaping @MainActor (CGSize) -> Void) {
        self.onResize = onResize
    }

    public func makeUIView(context: Context) -> UIView {
        let sensor = SensorView(frame: .zero)
        sensor.onResize = onResize
        sensor.isUserInteractionEnabled = false
        sensor.accessibilityElementsHidden = true
        return sensor
    }

    public func updateUIView(_ view: UIView, context: Context) {
        (view as? SensorView)?.onResize = onResize
    }

    private final class SensorView: UIView {
        var onResize: (@MainActor (CGSize) -> Void)?
        private var lastSize: CGSize?

        override func layoutSubviews() {
            super.layoutSubviews()
            let size = CGSize(width: bounds.width.rounded(), height: bounds.height.rounded())
            guard window != nil, size.width.isFinite, size.height.isFinite,
                  size.width > 0, size.height > 0, size != lastSize else { return }
            lastSize = size
            Task { @MainActor [weak self] in
                guard let self, self.window != nil, self.lastSize == size else { return }
                self.onResize?(size)
            }
        }
    }
}

/// The exact five strokes in the web's public/logo.svg, in a 42-unit artboard.
/// Keep the mark decorative; the element containing it owns the localized name.
public struct SpeaklyBrandMark: View {
    public init() {}

    public var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let unit = side / 42
            let origin = CGPoint(x: (size.width - side) / 2, y: (size.height - side) / 2)
            let box = CGRect(origin: origin, size: CGSize(width: side, height: side))
            let background = RoundedRectangle(cornerRadius: 7 * unit).path(in: box)
            context.fill(background, with: .color(SpeaklyWeb.brandFill))
            var bars = Path()
            let segments: [(CGFloat, CGFloat, CGFloat)] = [(11, 18, 24), (16, 14, 28), (21, 10, 32),
                                                           (26, 17, 27), (31, 21, 25)]
            for (x, from, to) in segments {
                bars.move(to: CGPoint(x: origin.x + x * unit, y: origin.y + from * unit))
                bars.addLine(to: CGPoint(x: origin.x + x * unit, y: origin.y + to * unit))
            }
            context.stroke(bars, with: .color(SpeaklyWeb.nightInk),
                           style: StrokeStyle(lineWidth: 2.7 * unit, lineCap: .round))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Small decorative outline for the labeled guide control, drawn without an image asset.
public struct SpeaklyGuideMark: Shape {
    public init() {}

    public func path(in rect: CGRect) -> Path {
        let u = min(rect.width, rect.height) / 20
        let x = rect.midX - 10 * u
        let y = rect.midY - 10 * u
        func point(_ a: CGFloat, _ b: CGFloat) -> CGPoint { CGPoint(x: x + a * u, y: y + b * u) }

        let face = CGRect(x: x + 3 * u, y: y + 6 * u, width: 14 * u, height: 11 * u)
        var shape = RoundedRectangle(cornerRadius: 2 * u).path(in: face)
        let strokes: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (10, 6, 10, 2.5), (7, 3, 10, 3), (1, 10, 1, 14), (19, 10, 19, 14),
            (7.5, 10.5, 7.5, 12), (12.5, 10.5, 12.5, 12),
        ]
        for (x0, y0, x1, y1) in strokes {
            shape.move(to: point(x0, y0))
            shape.addLine(to: point(x1, y1))
        }
        return shape.strokedPath(StrokeStyle(lineWidth: 1.6 * u, lineCap: .round, lineJoin: .round))
    }
}

public struct SpeaklyEyebrow: View {
    private let text: String

    public init(_ text: String) { self.text = text }

    public var body: some View {
        Text(verbatim: text)
            .textCase(.uppercase)
            .font(WebTypeface.font(.mono, size: 11, relativeTo: .caption2, weight: .medium))
            .tracking(1.1)
            .foregroundStyle(SpeaklyWeb.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

public struct SpeaklyDisplay: View {
    private let text: String
    private let designSize: CGFloat
    private let style: Font.TextStyle
    @ScaledMetric private var points: CGFloat

    public init(_ text: String, style: Font.TextStyle = .largeTitle) {
        self.text = text
        self.style = style
        // The hero uses a 25–26pt editorial heading on phones, not an iOS 34pt navigation title.
        let size: CGFloat = switch style {
        case .largeTitle: 26
        case .title: 24
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        default: 17
        }
        self.designSize = size
        _points = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    public var body: some View {
        Text(verbatim: text)
            .font(WebTypeface.font(.newsreader, size: designSize, relativeTo: style, fallbackSize: points))
            .tracking(-0.025 * points)
            .foregroundStyle(SpeaklyWeb.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct WebControl: ViewModifier {
    let filled: Bool
    let night: Bool
    let pressed: Bool
    @Environment(\.isEnabled) private var enabled

    func body(content: Content) -> some View {
        let background = !enabled ? SpeaklyWeb.surfaceMuted
            : filled ? (night ? SpeaklyWeb.night : SpeaklyWeb.brandFill)
            : pressed ? SpeaklyWeb.surfaceMuted : SpeaklyWeb.surface
        let foreground = !enabled ? SpeaklyWeb.muted : filled ? SpeaklyWeb.nightInk : SpeaklyWeb.ink
        let shape = RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous)
        content
            .font(SpeaklyWeb.contextLabel(selected: true))
            .multilineTextAlignment(.center)
            .foregroundStyle(foreground)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .frame(minWidth: 44, minHeight: 44)
            .background(background, in: shape)
            .overlay {
                shape.strokeBorder(filled && enabled && !night ? SpeaklyWeb.brandFill : SpeaklyWeb.lineStrong)
                    .allowsHitTesting(false)
            }
            .opacity(pressed && enabled ? 0.85 : 1)
            .contentShape(Rectangle())
    }
}

/// A single prominent control tracks the current audio action, without recoloring adjacent controls.
public struct SpeaklyAudioButtonStyle: ButtonStyle {
    public enum Mode { case idle, primary, stop }
    private let mode: Mode

    public init(_ mode: Mode) { self.mode = mode }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(WebControl(filled: mode != .idle, night: mode == .stop,
                                                 pressed: configuration.isPressed))
    }
}

public struct SpeaklyPrimaryButtonStyle: ButtonStyle {
    private let night: Bool

    public init(night: Bool = false) { self.night = night }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(WebControl(filled: true, night: night, pressed: configuration.isPressed))
    }
}

/// Filled when this control is the learner's next step, outlined otherwise. The control
/// keeps its place and stays enabled; only the emphasis moves.
public struct SpeaklyStepButtonStyle: ButtonStyle {
    private let primary: Bool

    public init(primary: Bool) { self.primary = primary }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(WebControl(filled: primary, night: false, pressed: configuration.isPressed))
    }
}

/// Secondary actions that read as text. The whole 44-point row is the target; a frame placed
/// outside a Button only adds space around the words.
public struct SpeaklyLinkButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View { LinkLabel(configuration: configuration) }

    private struct LinkLabel: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var enabled

        var body: some View {
            configuration.label
                .multilineTextAlignment(.leading)
                .foregroundStyle(!enabled ? SpeaklyWeb.muted
                                 : configuration.role == .destructive ? SpeaklyWeb.danger : SpeaklyWeb.accentDark)
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
                .opacity(configuration.isPressed || !enabled ? 0.6 : 1)
        }
    }
}

/// A small ⓘ that shows the details a screen used to print inline. Keep the visible
/// copy to one short line and move privacy or technical notes here.
public struct SpeaklyInfoButton: View {
    private let title: String
    private let message: String
    private let identifier: String?
    @State private var shown = false

    public init(_ title: String, message: String, identifier: String? = nil) {
        self.title = title
        self.message = message
        self.identifier = identifier
    }

    public var body: some View {
        Button { shown = true } label: {
            Image(systemName: "info.circle")
                .font(.body)
                .foregroundStyle(SpeaklyWeb.accentDark)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier ?? "")
        .alert(title, isPresented: $shown) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message)
        }
    }
}

/// One collapsed row for secondary tools, so the main task stays in the first viewport.
public struct SpeaklyMoreOptions<Content: View>: View {
    private let title: String
    private let identifier: String
    private let content: Content
    @State private var expanded = false

    public init(_ title: String, identifier: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.identifier = identifier
        self.content = content()
    }

    public var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 8) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 4)
        } label: {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(SpeaklyWeb.accentDark)
                .frame(minHeight: 44)
        }
        .tint(SpeaklyWeb.accentDark)
        .accessibilityIdentifier(identifier)
    }
}

public struct SpeaklySecondaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(WebControl(filled: false, night: false, pressed: configuration.isPressed))
    }
}
#endif
