#if os(iOS)
import SpeaklyCore
import SwiftUI

/// Change only the example voice. Never time-stretch a learner’s take,
/// edit a saved recording, or affect an active player or recording.
struct SamplePacePicker: View {
    let model: PracticeModel
    let english: Bool
    @Environment(ReviewModel.self) private var review: ReviewModel?

    var body: some View {
        if let review, let page = review.page {
            HStack {
                Text(english ? "Sample speed" : "Tốc độ nghe mẫu")
                Spacer()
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
                    Label(page.pace.label, systemImage: "speedometer")
                        .frame(minWidth: 64, minHeight: 44)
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
