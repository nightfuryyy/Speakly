#if os(iOS)
import SpeaklyCore
import SwiftUI
import UIKit

/// Embed in a Form. This is a daily invitation, not a claim that cards are due.
public struct ReviewReminderSection: View {
    private let model: ReviewReminderModel
    private let english: Bool
    @Environment(\.openURL) private var openURL

    public init(model: ReviewReminderModel, english: Bool) {
        self.model = model
        self.english = english
    }

    private func text(_ vi: String, _ en: String) -> String { english ? en : vi }

    public var body: some View {
        Section {
            Toggle(text("Nhắc ôn hằng ngày", "Daily review reminder"), isOn: Binding(
                get: { model.preference.enabled },
                set: { model.setEnabled($0, english: english) }
            ))
            .accessibilityIdentifier("review.reminder.enabled")
            DatePicker(
                text("Giờ nhắc", "Reminder time"),
                selection: Binding(
                    get: { model.preference.time.pickerValue },
                    set: { date in
                        if let time = ReviewTime(pickerValue: date) {
                            model.setTime(time, english: english)
                        }
                    }
                ),
                displayedComponents: .hourAndMinute
            )
            .environment(\.timeZone, ReviewTime.pickerZone)
            .accessibilityIdentifier("review.reminder.time")
            status
        } header: {
            Text(text("Ôn tập", "Review"))
        } footer: {
            Text(text(
                "Mỗi ngày một lời nhắc theo giờ địa phương, kể cả khi chưa có thẻ đến hạn. "
                    + "Bấm thông báo để mở Ôn tập. Lịch chỉ lưu trên máy.",
                "One daily reminder at local time, even when no cards are due. "
                    + "Tap it to open Review. The schedule stays on this device."
            ))
        }
    }

    @ViewBuilder private var status: some View {
        switch model.phase {
        case .off:
            EmptyView()
        case .checking:
            ProgressView(text("Đang kiểm tra lịch…", "Checking schedule…"))
        case .scheduled:
            Label(text("Đã đặt lịch", "Scheduled"), systemImage: "bell.badge")
                .accessibilityIdentifier("review.reminder.scheduled")
        case .blocked:
            Text(text(
                "Chưa được phép hiện thông báo. Nếu đã cấp quyền trong Cài đặt, hãy bật lại lời nhắc.",
                "Notifications are unavailable. After allowing them in Settings, turn the reminder on again."
            ))
            .accessibilityIdentifier("review.reminder.blocked")
            if let settings = URL(string: UIApplication.openNotificationSettingsURLString) {
                Button(text("Mở Cài đặt thông báo", "Open notification settings")) { openURL(settings) }
                    .accessibilityIdentifier("review.reminder.settings")
            }
        case .failed:
            Text(text("Chưa đặt được lịch. Hãy thử bật lại lời nhắc.",
                      "Could not schedule the reminder. Try turning it on again."))
                .accessibilityIdentifier("review.reminder.failed")
        }
    }
}

private struct ReviewReminderLifecycle: ViewModifier {
    let model: ReviewReminderModel
    let english: Bool
    let canOpenReview: Bool
    let openReview: @MainActor () -> Void
    @Environment(\.scenePhase) private var phase
    @Environment(\.timeZone) private var timeZone

    func body(content: Content) -> some View {
        content
            .onChange(of: phase, initial: true) { _, value in
                if value == .active { model.reconcile(english: english) }
            }
            .onChange(of: english) { _, value in model.reconcile(english: value) }
            .onChange(of: timeZone.identifier) { _, _ in model.reconcile(english: english) }
            .onChange(of: model.pendingReview && phase == .active && canOpenReview, initial: true) {
                _, ready in
                if ready {
                    model.consumeReviewTap()
                    openReview()
                }
            }
    }
}

extension View {
    /// Attach once above navigation, not to the Settings sheet. Wait until a
    /// recording, import or other non-interruptible flow has safely finished.
    @MainActor public func reviewReminderLifecycle(
        model: ReviewReminderModel, english: Bool, canOpenReview: Bool,
        openReview: @escaping @MainActor () -> Void
    ) -> some View {
        modifier(ReviewReminderLifecycle(
            model: model, english: english, canOpenReview: canOpenReview, openReview: openReview))
    }
}
#endif
