#if os(iOS)
import Foundation
import SpeaklyCore
import UserNotifications

@MainActor
public final class DeviceReviewNotifications: ReviewNotifications {
    private let center = UNUserNotificationCenter.current()

    public init() {}

    public func permission() async -> ReviewNotificationPermission {
        await withCheckedContinuation { continuation in
            center.getNotificationSettings { settings in
                let result: ReviewNotificationPermission
                switch settings.authorizationStatus {
                case .notDetermined: result = .notDetermined
                case .denied: result = .denied
                case .authorized:
                    let visible = settings.alertSetting == .enabled
                        || settings.notificationCenterSetting == .enabled
                        || settings.lockScreenSetting == .enabled
                    result = visible ? .authorized : .restricted
                case .ephemeral, .provisional: result = .restricted
                @unknown default: result = .restricted
                }
                continuation.resume(returning: result)
            }
        }
    }

    public func requestPermission() async throws {
        // No badges, sounds, provisional authorization, APNs token or network.
        _ = try await center.requestAuthorization(options: [.alert])
    }

    public func contains(_ reminder: ReviewReminderRequest) async -> Bool {
        await withCheckedContinuation { continuation in
            center.getPendingNotificationRequests { requests in
                let matches = requests.contains { request in
                    guard request.identifier == ReviewReminderRequest.identifier,
                          let trigger = request.trigger as? UNCalendarNotificationTrigger,
                          request.content.title == reminder.title,
                          request.content.body == reminder.body,
                          let next = trigger.nextTriggerDate() else { return false }
                    if let delivery = reminder.delivery {
                        return !trigger.repeats && abs(next.timeIntervalSince(delivery)) < 1
                    }
                    guard trigger.repeats else { return false }
                    let date = trigger.dateComponents
                    return date.hour == reminder.time.hour && date.minute == reminder.time.minute
                        && date.timeZone == nil && date.weekday == nil && date.day == nil
                        && date.month == nil && date.year == nil
                }
                continuation.resume(returning: matches)
            }
        }
    }

    public func replace(with reminder: ReviewReminderRequest) async throws {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        let trigger = UNCalendarNotificationTrigger(dateMatching: reminder.components,
                                                    repeats: reminder.delivery == nil)
        let request = UNNotificationRequest(
            identifier: ReviewReminderRequest.identifier, content: content, trigger: trigger)
        // Reusing the identifier replaces an earlier schedule, without duplicates.
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            center.add(request) { error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume() }
            }
        }
    }

    public func cancelReview() {
        let ids = [ReviewReminderRequest.identifier]
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }
}

/// Retain for the app lifetime. Install at launch, before the first scene appears.
public final class ReviewReminderDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let onReview: @MainActor @Sendable () -> Void

    public init(onReview: @escaping @MainActor @Sendable () -> Void) {
        self.onReview = onReview
        super.init()
    }

    @MainActor
    public func install() {
        UNUserNotificationCenter.current().delegate = self
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let request = response.notification.request
        guard ReviewReminderRequest.opensReview(
            id: request.identifier, localCalendar: request.trigger is UNCalendarNotificationTrigger,
            defaultAction: response.actionIdentifier == UNNotificationDefaultActionIdentifier
        ) else { return }
        await onReview()
    }
}
#endif
