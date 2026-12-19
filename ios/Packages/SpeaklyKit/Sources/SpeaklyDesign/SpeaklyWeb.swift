#if os(iOS)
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
}

public extension View {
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

public struct SpeaklyEyebrow: View {
    private let text: String

    public init(_ text: String) { self.text = text }

    public var body: some View {
        Text(verbatim: text)
            .textCase(.uppercase)
            .font(.system(.caption2, design: .monospaced, weight: .medium))
            .tracking(1.1)
            .foregroundStyle(SpeaklyWeb.muted)
            .fixedSize(horizontal: false, vertical: true)
    }
}

public struct SpeaklyDisplay: View {
    private let text: String
    @ScaledMetric private var points: CGFloat

    public init(_ text: String, style: Font.TextStyle = .largeTitle) {
        self.text = text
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
        _points = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    public var body: some View {
        Text(verbatim: text)
            .font(.system(size: points, weight: .regular, design: .serif))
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
            .font(.subheadline.weight(.semibold))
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

public struct SpeaklyPrimaryButtonStyle: ButtonStyle {
    private let night: Bool

    public init(night: Bool = false) { self.night = night }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(WebControl(filled: true, night: night, pressed: configuration.isPressed))
    }
}

public struct SpeaklySecondaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label.modifier(WebControl(filled: false, night: false, pressed: configuration.isPressed))
    }
}
#endif
