#if DEBUG && targetEnvironment(simulator) && !INSTALL_A
import Foundation
import SpeaklyCore

/// In-process only. Exercise the real pending-tap routing without reading or
/// changing notification permissions or a device reminder on the host.
@MainActor
final class SimulatorReviewReminder: ReviewNotifications, ReviewReminderStore {
    static var isolated: Bool {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-uiTesting"), let position = args.firstIndex(of: "-fixtureRun"),
              args.indices.contains(position + 1) else { return false }
        return UUID(uuidString: args[position + 1]) != nil
    }

    static var canTap: Bool {
        isolated && SimulatorReviewFiles.run != nil
            && ProcessInfo.processInfo.arguments.contains("-reminderFixture")
    }

    private var scheduled: ReviewReminderRequest?
    var preference = ReviewReminderPreference(enabled: SimulatorReviewReminder.canTap)
    func permission() async -> ReviewNotificationPermission { .authorized }
    func requestPermission() async throws { throw CancellationError() }
    func contains(_ reminder: ReviewReminderRequest) async -> Bool { scheduled == reminder }
    func replace(with reminder: ReviewReminderRequest) async throws { scheduled = reminder }
    func cancelReview() { scheduled = nil }
}
#endif
