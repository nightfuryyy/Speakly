#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// Change only the example voice. Never time-stretch a learner’s take,
/// edit a saved recording, or affect an active player or recording.
struct SamplePacePicker: View {
    let model: PracticeModel
    let english: Bool
    var compact = false
    @ScaledMetric(relativeTo: .footnote) private var compactWidth = 94.0
    @Environment(ReviewModel.self) private var review: ReviewModel?

    init(model: PracticeModel, english: Bool, compact: Bool = false) {
        self.model = model
        self.english = english
        self.compact = compact
    }

    var body: some View {
        if let review, let page = review.page {
            HStack {
                if !compact {
                    Text(english ? "Sample speed" : "Tốc độ nghe mẫu")
                    Spacer()
                }
                Menu {
                    ForEach(SamplePace.allCases, id: \.self) { choice in
                        Button {
                            if choice != page.pace { review.change(.pace(choice)) }
                        } label: {
                            if choice == page.pace { Label(choice.label, systemImage: "checkmark") }
                            else { Text(choice.label) }
                        }
                    }
                } label: {
                    if compact {
                        HStack(spacing: 5) {
                            Text(page.pace.label)
                            Spacer(minLength: 4)
                            Image(systemName: "chevron.down").font(.caption2)
                        }
                        .font(.system(.footnote, design: .monospaced, weight: .semibold))
                        .padding(.horizontal, 8)
                        .frame(width: compactWidth)
                        .frame(minHeight: 44)
                        .foregroundStyle(SpeaklyWeb.ink)
                        .background(SpeaklyWeb.surface, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
                        .overlay { RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous).strokeBorder(SpeaklyWeb.muted)
                                .allowsHitTesting(false) }
                    } else {
                        Label(page.pace.label, systemImage: "speedometer")
                            .frame(minWidth: 64, minHeight: 44)
                    }
                }
                .accessibilityLabel(english ? "Sample speed" : "Tốc độ nghe mẫu")
                .accessibilityValue(page.pace.label)
                .accessibilityIdentifier("audio.pace")
                .disabled(model.mode != .idle || review.saving)
            }
            .font(.callout)
        }
    }
}
#endif
