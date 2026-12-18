import Foundation
import SpeaklyCore

/// Device preferences only. Not part of the web backup or account sync.
@MainActor
public final class DeviceReminderStore: ReviewReminderStore {
    private let defaults: UserDefaults
    private let key = "speakly.review.reminder.v1"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var preference: ReviewReminderPreference {
        get {
            guard let bytes = defaults.data(forKey: key),
                  let saved = try? JSONDecoder().decode(ReviewReminderPreference.self, from: bytes)
            else { return ReviewReminderPreference() }
            return saved
        }
        set {
            defaults.set(try? JSONEncoder().encode(newValue), forKey: key)
        }
    }
}
