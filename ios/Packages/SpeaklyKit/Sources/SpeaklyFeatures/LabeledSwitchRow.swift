#if os(iOS)
import SwiftUI

/// Keep the native switch as the named accessibility control, even in a
/// scrolling Form. The separate visible label activates the same binding.
struct LabeledSwitchRow: View {
    let title: String
    let identifier: String
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: 12) {
            Button { isOn.toggle() } label: {
                Text(verbatim: title)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
            Toggle(isOn: $isOn) { Text(verbatim: title) }
                .labelsHidden()
                .toggleStyle(.switch)
                .fixedSize()
                .accessibilityLabel(Text(verbatim: title))
                .accessibilityIdentifier(identifier)
        }
        .accessibilityElement(children: .contain)
    }
}
#endif
