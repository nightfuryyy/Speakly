#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

extension ReviewScreen {
    var modeRail: some View {
        HStack(spacing: 8) {
            modeButton(t("Ôn câu đã lưu", "Saved sentences"), sentences, "review.sentences") { sentences = true }
            modeButton(t("Flashcard", "Flashcards"), !sentences, "review.flashcards") { sentences = false }
        }
        .frame(maxWidth: .infinity)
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

    var header: some View {
        SpeaklyDisplay(t("Ôn tập", "Review"), style: .title)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("review.home.title")
    }
}

/// The collection's entire heading opens the card. The disclosure arrow is
/// decorative; VoiceOver and touch use the same explicit, 44-point button.
struct ReviewCollectionDisclosure: DisclosureGroupStyle {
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
#endif
