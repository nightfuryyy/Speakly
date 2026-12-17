import Foundation

/// A floating, local wall-clock time. Never store an absolute date or a fixed UTC offset.
public struct ReviewTime: Codable, Equatable, Sendable {
    public let hour: Int
    public let minute: Int

    public init?(hour: Int, minute: Int) {
        guard (0..<24).contains(hour), (0..<60).contains(minute) else { return nil }
        self.hour = hour
        self.minute = minute
    }

    private init() {
        hour = 19
        minute = 0
    }

    public static let initial = ReviewTime()
    private enum CodingKeys: String, CodingKey { case hour, minute }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let hour = try container.decode(Int.self, forKey: .hour)
        let minute = try container.decode(Int.self, forKey: .minute)
        guard let valid = ReviewTime(hour: hour, minute: minute) else {
            throw DecodingError.dataCorruptedError(
                forKey: .hour, in: container, debugDescription: "Invalid local review time")
        }
        self = valid
    }

    /// Leave date, calendar and zone unspecified. The OS, not an 86,400s timer,
    /// determines the next matching local time, including clock changes.
    public var components: DateComponents {
        DateComponents(hour: hour, minute: minute)
    }

    /// Only schedule the first *future* local slot at or after the real
    /// deadline. Missing DST times are skipped; the first repeated slot wins.
    public func firstSlot(due: Date, now: Date = Date(), timeZone: TimeZone = .current) -> Date? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        var clock = components
        clock.second = 0
        let anchor = max(now, due.addingTimeInterval(-1))
        guard let candidate = calendar.nextDate(after: anchor, matching: clock,
                                                matchingPolicy: .strict, repeatedTimePolicy: .first)
        else { return nil }
        if candidate >= due, candidate > now { return candidate }
        return calendar.nextDate(after: max(now, due), matching: clock, matchingPolicy: .strict,
                                 repeatedTimePolicy: .first)
    }

    // A fixed reference day in UTC only for DatePicker. Even if today has no
    // local 02:30, the user can still pick 02:30 for their daily reminder.
    public static let pickerZone = TimeZone(secondsFromGMT: 0) ?? TimeZone.current
    public var pickerValue: Date {
        Date(timeIntervalSinceReferenceDate: TimeInterval(hour * 3600 + minute * 60))
    }

    public init?(pickerValue: Date) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Self.pickerZone
        self.init(hour: calendar.component(.hour, from: pickerValue),
                  minute: calendar.component(.minute, from: pickerValue))
    }
}

public struct ReviewReminderPreference: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var time: ReviewTime
    public var dueOnly: Bool

    public init(enabled: Bool = false, time: ReviewTime = .initial, dueOnly: Bool = false) {
        self.dueOnly = dueOnly
        self.enabled = enabled
        self.time = time
    }

    private enum CodingKeys: String, CodingKey { case enabled, time, dueOnly }
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try values.decode(Bool.self, forKey: .enabled)
        time = try values.decode(ReviewTime.self, forKey: .time)
        dueOnly = try values.decodeIfPresent(Bool.self, forKey: .dueOnly) ?? false
    }
}

public struct ReviewReminderRequest: Equatable, Sendable {
    public static let identifier = "speakly.review.daily.v1"
    public var time: ReviewTime
    public var english: Bool

    /// Nil for the daily invitation; a checked absolute instant for a single review.
    public let delivery: Date?
    public var components: DateComponents {
        guard let delivery else { return time.components }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.dateComponents([.calendar, .timeZone, .year, .month, .day,
                                        .hour, .minute, .second], from: delivery)
    }

    public init(time: ReviewTime, english: Bool, delivery: Date? = nil) {
        self.delivery = delivery
        self.time = time
        self.english = english
    }

    public var title: String { english ? "Review with Speakly" : "Ôn tập cùng Speakly" }
    public var body: String {
        english ? "Take a few minutes to practise English." : "Dành vài phút luyện lại tiếng Anh nhé."
    }

    /// Recognise only an explicit tap on our own local calendar reminder.
    /// Never interpret URLs or arbitrary notification payloads as commands.
    public static func opensReview(id: String, localCalendar: Bool, defaultAction: Bool) -> Bool {
        id == identifier && localCalendar && defaultAction
    }
}

public enum ReviewNotificationPermission: Sendable, Equatable {
    case notDetermined, authorized, denied, restricted
}

@MainActor
public protocol ReviewReminderStore: AnyObject {
    var preference: ReviewReminderPreference { get set }
}

@MainActor
public protocol ReviewNotifications: AnyObject {
    func permission() async -> ReviewNotificationPermission
    func requestPermission() async throws
    func contains(_ reminder: ReviewReminderRequest) async -> Bool
    func replace(with reminder: ReviewReminderRequest) async throws
    func cancelReview()
}
