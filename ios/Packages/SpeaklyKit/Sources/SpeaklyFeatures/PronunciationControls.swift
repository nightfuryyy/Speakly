#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI
import UIKit

/// All lesson content scrolls, including the last action at larger type sizes.
struct PronunciationPage<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) { content }
                .frame(maxWidth: 700, alignment: .leading)
                .padding(14)
                .frame(maxWidth: .infinity)
        }
        .foregroundStyle(SpeaklyWeb.ink)
        .scrollDismissesKeyboard(.interactively)
        .speaklyPage()
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PronunciationCard<Content: View>: View {
    let title: String?
    let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title { SpeaklyDisplay(title, style: .title3) }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .speaklyPanel()
    }
}

struct PronunciationGuideHeading: View {
    let title: String
    let icon: String

    var body: some View {
        Label {
            Text(verbatim: title).font(.headline)
        } icon: {
            Image(systemName: icon).foregroundStyle(SpeaklyWeb.accentDark).accessibilityHidden(true)
        }
        .accessibilityAddTraits(.isHeader)
    }
}

struct PronunciationGuideDisclosure<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 10)
        } label: {
            Text(verbatim: title)
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .padding(.horizontal, 10)
        .background(SpeaklyWeb.surfaceMuted, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius))
    }
}

/// Do not truncate mode labels or IPA at accessibility sizes. At ordinary sizes this
/// is a two-column grid with cards that can grow vertically to fit long translations.
struct PronunciationPairLayout<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(minimum: 0), spacing: 8, alignment: .top),
                            count: typeSize >= .xxxLarge ? 1 : 2)
        LazyVGrid(columns: columns, alignment: .leading, spacing: 8) { content }
    }
}

/// Draw full-width action targets while keeping SwiftUI's real Button semantics.
struct PronunciationActionStyle: ButtonStyle {
    var primary = false
    var selected = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let fill = !enabled ? SpeaklyWeb.surfaceMuted
            : primary ? SpeaklyWeb.brandFill
            : selected ? SpeaklyWeb.accentSoft
            : configuration.isPressed ? SpeaklyWeb.surfaceMuted : SpeaklyWeb.surface
        let text = !enabled ? SpeaklyWeb.muted
            : primary ? SpeaklyWeb.nightInk
            : selected ? SpeaklyWeb.accentDark : SpeaklyWeb.ink
        let shape = RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius)
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(text)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(fill, in: shape)
            .overlay {
                shape.strokeBorder(primary && enabled ? SpeaklyWeb.brandFill
                    : selected && enabled ? SpeaklyWeb.accentLine : SpeaklyWeb.lineStrong)
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
    }
}

nonisolated struct PronunciationOption<Value: Hashable>: Identifiable {
    let id: Value
    let title: String
    var detail: String? = nil
}

nonisolated struct PronunciationOptionGroup<Value: Hashable>: Identifiable {
    let id: String
    let title: String?
    let rows: [PronunciationOption<Value>]
}

/// An accessible selection list with original labels, optional headings and no clipped
/// trailing summary. A canceled selection doesn't change the current lesson or take.
struct PronunciationSelector<Value: Hashable>: View {
    let title: String
    let current: Value
    let summary: String
    let groups: [PronunciationOptionGroup<Value>]
    let english: Bool
    var onOpen: (() -> Void)? = nil
    let select: (Value) -> Void
    @State private var showChoices = false

    var body: some View {
        Button {
            onOpen?()
            showChoices = true
        } label: {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: title).font(.caption).foregroundStyle(SpeaklyWeb.muted)
                    Text(verbatim: summary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").accessibilityHidden(true)
            }
        }
        .buttonStyle(PronunciationActionStyle())
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: summary))
        .sheet(isPresented: $showChoices) {
            NavigationStack {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(groups) { group in
                            if let name = group.title {
                                SpeaklyDisplay(name, style: .title3)
                                    .accessibilityIdentifier("pronunciation.group." + group.id)
                            }
                            ForEach(group.rows) { item in
                                Button {
                                    select(item.id)
                                    showChoices = false
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(verbatim: item.title)
                                            if let detail = item.detail {
                                                Text(verbatim: detail).font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                                            }
                                        }
                                        Spacer(minLength: 0)
                                        if item.id == current {
                                            Image(systemName: "checkmark").accessibilityHidden(true)
                                        }
                                    }
                                }
                                .buttonStyle(PronunciationActionStyle(selected: item.id == current))
                                .accessibilityAddTraits(item.id == current ? .isSelected : [])
                            }
                        }
                    }
                    .frame(maxWidth: 700)
                    .padding(14)
                    .frame(maxWidth: .infinity)
                }
                .speaklyPage()
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(english ? "Close" : "Đóng") { showChoices = false }
                    }
                }
            }
        }
    }
}

/// Reuse the stored sample preference rather than creating a second playback setting.
/// No time-stretching is applied to the learner's recording.
struct PronunciationPace: View {
    @Environment(ReviewModel.self) private var review: ReviewModel?
    let english: Bool
    let disabled: Bool

    var body: some View {
        let label = english ? "Sample speed" : "Tốc độ nghe mẫu"
        let selected = review?.page?.pace ?? .normal
        if let review, review.canEdit {
            Menu {
                ForEach(SamplePace.allCases, id: \.self) { choice in
                    Button {
                        if choice != selected { review.change(.pace(choice)) }
                    } label: {
                        if choice == selected { Label(choice.label, systemImage: "checkmark") }
                        else { Text(choice.label) }
                    }
                }
            } label: {
                Label(label + " · " + selected.label, systemImage: "speedometer")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            }
            .accessibilityLabel(label)
            .accessibilityValue(selected.label)
            .accessibilityIdentifier("pronunciation.pace")
            .disabled(disabled)
        } else {
            Text(label + " · " + selected.label).font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                .accessibilityIdentifier("pronunciation.pace.current")
        }
    }
}

struct PronunciationSourceNote: View {
    let source: PronunciationSampleSource
    let english: Bool

    var body: some View {
        switch source {
        case .bundled:
            Text(english ? "Bundled example audio" : "Bản mẫu đi kèm ứng dụng")
                .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
        case .deviceUS:
            Text(english ? "Device voice · US English" : "Giọng Anh–Mỹ trên máy")
                .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
        case .unspecified:
            EmptyView()
        }
    }
}

/// Each screen declares one status for each distinct action location. Only the
/// current location can draw or announce the error, including on VoiceOver.
struct PronunciationStatus: View {
    let english: Bool
    let player: PronunciationPlayback
    let location: PronunciationPlayback.Location

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if player.location == location {
                if let error = player.error {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.circle").accessibilityHidden(true)
                        Text(VoiceNotice.message(error, english: english))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("pronunciation.error")
                    }
                    .font(.callout)
                    .foregroundStyle(SpeaklyWeb.danger)
                    if error == .microphoneDenied {
                        OpenAppSettingsButton(english: english, identifier: "pronunciation.error.settings")
                    }
                }
                if player.state == .playback {
                    Button(english ? "Stop playback" : "Dừng phát", systemImage: "stop.fill") { player.cancel() }
                        .buttonStyle(PronunciationActionStyle())
                        .accessibilityIdentifier("pronunciation.stopPlayback")
                }
            }
        }
        .onChange(of: player.errorStamp) { _, _ in
            if player.location == location, let error = player.error, UIAccessibility.isVoiceOverRunning {
                UIAccessibility.post(notification: .announcement, argument: VoiceNotice.message(error, english: english))
            }
        }
    }
}
#endif
