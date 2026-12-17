import Foundation
import SpeaklyCore
@testable import SpeaklyFeatures
import SpeaklyServices
import Testing

@MainActor
private final class ReminderMemory: ReviewReminderStore {
    var preference = ReviewReminderPreference()
}

@MainActor
private final class ReminderFake: ReviewNotifications {
    enum Failure: Error { case rejected }

    var status: ReviewNotificationPermission = .authorized
    var afterRequest: ReviewNotificationPermission = .authorized
    var prompts = 0
    var adds = 0
    var pending: ReviewReminderRequest?
    var failAdd = false
    var ignoreAdd = false
    var duringAdd: (() -> Void)?
    var duringPrompt: (() -> Void)?

    func permission() async -> ReviewNotificationPermission { status }
    func requestPermission() async throws {
        prompts += 1
        duringPrompt?()
        status = afterRequest
    }
    func contains(_ reminder: ReviewReminderRequest) async -> Bool { pending == reminder }
    func replace(with reminder: ReviewReminderRequest) async throws {
        adds += 1
        if failAdd { throw Failure.rejected }
        let callback = duringAdd
        duringAdd = nil
        callback?()
        if !ignoreAdd { pending = reminder }
    }
    func cancelReview() { pending = nil }
}

@MainActor
@Test func reviewIsOptInAndReconcilesWithoutPrompting() async {
    let memory = ReminderMemory()
    let device = ReminderFake()
    device.status = .notDetermined
    device.pending = ReviewReminderRequest(time: .initial, english: true)
    let model = ReviewReminderModel(store: memory, notifications: device)
    model.reconcile(english: false)
    await model.waitForUpdates()
    #expect(device.pending == nil)
    #expect(device.prompts == 0)
    #expect(model.phase == .off)

    model.setEnabled(true, english: false)
    await model.waitForUpdates()
    #expect(memory.preference.enabled)
    #expect(model.phase == .scheduled)
    #expect(device.prompts == 1)
    #expect(device.pending == ReviewReminderRequest(time: .initial, english: false))

    let relaunched = ReviewReminderModel(store: memory, notifications: device)
    relaunched.reconcile(english: false)
    await relaunched.waitForUpdates()
    #expect(device.adds == 1)
    device.pending = nil
    relaunched.reconcile(english: false)
    await relaunched.waitForUpdates()
    #expect(device.adds == 2)
    #expect(device.prompts == 1)
    device.status = .denied
    relaunched.reconcile(english: false)
    await relaunched.waitForUpdates()
    #expect(relaunched.phase == .blocked)
    #expect(!memory.preference.enabled)
    #expect(device.pending == nil)
    device.status = .authorized
    relaunched.reconcile(english: true)
    #expect(device.pending == nil)
    #expect(device.prompts == 1)
}

@MainActor
@Test func reviewDenialOrRestrictionAlwaysFailsClosed() async {
    for state in [ReviewNotificationPermission.denied, .restricted, .notDetermined] {
        let memory = ReminderMemory()
        let device = ReminderFake()
        device.status = state
        memory.preference.enabled = true
        let model = ReviewReminderModel(store: memory, notifications: device)
        model.reconcile(english: true)
        await model.waitForUpdates()
        #expect(device.prompts == 0)
        #expect(device.adds == 0)
        #expect(!memory.preference.enabled)
        #expect(model.phase == .blocked)
    }
    let memory = ReminderMemory()
    let device = ReminderFake()
    device.status = .notDetermined
    device.afterRequest = .denied
    let model = ReviewReminderModel(store: memory, notifications: device)
    model.setEnabled(true, english: true)
    await model.waitForUpdates()
    #expect(device.prompts == 1)
    #expect(device.adds == 0)
    #expect(!memory.preference.enabled)
    #expect(model.phase == .blocked)
}

@MainActor
@Test func reviewClockAndLanguageReplaceOneDailyRequest() async throws {
    let memory = ReminderMemory()
    let device = ReminderFake()
    let model = ReviewReminderModel(store: memory, notifications: device)
    let morning = try #require(ReviewTime(hour: 7, minute: 5))
    let evening = try #require(ReviewTime(hour: 20, minute: 50))
    model.setTime(morning, english: false)
    #expect(memory.preference.time == morning)
    #expect(device.adds == 0)
    model.setEnabled(true, english: false)
    await model.waitForUpdates()
    #expect(device.pending == ReviewReminderRequest(time: morning, english: false))
    model.setTime(evening, english: false)
    await model.waitForUpdates()
    #expect(device.pending == ReviewReminderRequest(time: evening, english: false))
    model.reconcile(english: true)
    await model.waitForUpdates()
    #expect(device.pending == ReviewReminderRequest(time: evening, english: true))
    #expect(device.adds == 3)
    #expect(device.prompts == 0)
    model.setEnabled(false, english: true)
    #expect(device.pending == nil)
    #expect(memory.preference == ReviewReminderPreference(enabled: false, time: evening))
}

@MainActor
@Test func reviewDisableWinsOverDelayedPermissionOrScheduling() async {
    for busyRequesting in [true, false] {
        let memory = ReminderMemory()
        let device = ReminderFake()
        let model = ReviewReminderModel(store: memory, notifications: device)
        if busyRequesting {
            device.status = .notDetermined
            device.duringPrompt = { [weak model] in model?.setEnabled(false, english: false) }
        } else {
            device.duringAdd = { [weak model] in model?.setEnabled(false, english: false) }
        }
        model.setEnabled(true, english: false)
        await model.waitForUpdates()
        #expect(device.pending == nil)
        #expect(!memory.preference.enabled)
        #expect(model.phase == .off)
    }
}

@MainActor
@Test func reviewLatestTimeWinsOverEarlierSchedule() async throws {
    let memory = ReminderMemory()
    let device = ReminderFake()
    let model = ReviewReminderModel(store: memory, notifications: device)
    let later = try #require(ReviewTime(hour: 22, minute: 15))
    device.duringAdd = { [weak model] in model?.setTime(later, english: true) }
    model.setEnabled(true, english: false)
    await model.waitForUpdates()
    #expect(device.pending == ReviewReminderRequest(time: later, english: true))
    #expect(memory.preference == ReviewReminderPreference(enabled: true, time: later))
    #expect(device.adds == 2)
}

@MainActor
@Test func reviewOnlyClaimsSuccessForConfirmedScheduleAndPermission() async {
    for mode in 0...2 {
        let memory = ReminderMemory()
        let device = ReminderFake()
        let model = ReviewReminderModel(store: memory, notifications: device)
        switch mode {
        case 0: device.failAdd = true
        case 1: device.ignoreAdd = true
        default: device.duringAdd = { [weak device] in device?.status = .restricted }
        }
        model.setEnabled(true, english: false)
        await model.waitForUpdates()
        #expect(model.phase == (mode == 2 ? .blocked : .failed))
        #expect(!memory.preference.enabled)
        #expect(device.pending == nil)
    }
}

@MainActor
@Test func reviewTapRoutingIsExplicitAndSurvivesColdStart() {
    let id = ReviewReminderRequest.identifier
    #expect(ReviewReminderRequest.opensReview(id: id, localCalendar: true, defaultAction: true))
    #expect(!ReviewReminderRequest.opensReview(id: id, localCalendar: false, defaultAction: true))
    #expect(!ReviewReminderRequest.opensReview(id: id, localCalendar: true, defaultAction: false))
    #expect(!ReviewReminderRequest.opensReview(id: "other", localCalendar: true, defaultAction: true))
    let memory = ReminderMemory()
    memory.preference.enabled = true
    let model = ReviewReminderModel(store: memory, notifications: ReminderFake())
    model.receiveReviewTap()
    #expect(model.pendingReview)
    model.consumeReviewTap()
    #expect(!model.pendingReview)
    model.setEnabled(false, english: false)
    model.receiveReviewTap()
    #expect(!model.pendingReview)
}

@MainActor
@Test func reviewPersistenceRejectsBadTimeOrCorruptPreferences() throws {
    let suite = "speakly.test.review." + UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let store = DeviceReminderStore(defaults: defaults)
    #expect(!store.preference.enabled)
    let time = try #require(ReviewTime(hour: 23, minute: 59))
    store.preference = ReviewReminderPreference(enabled: true, time: time)
    #expect(DeviceReminderStore(defaults: defaults).preference == store.preference)
    for invalid in ["{}", #"{"enabled":true,"time":{"hour":24,"minute":59}}"#,
                    #"{"enabled":true,"time":{"hour":20,"minute":60}}"#] {
        defaults.set(Data(invalid.utf8), forKey: "speakly.review.reminder.v1")
        #expect(store.preference == ReviewReminderPreference())
    }
}

@Test func reviewWallClockSurvivesDSTAndTimeZoneChanges() throws {
    let time = try #require(ReviewTime(hour: 9, minute: 0))
    #expect(time.components.timeZone == nil)
    #expect(time.components.calendar == nil)
    #expect(time.components.day == nil)
    #expect(time.components.second == nil)
    #expect(ReviewTime(hour: -1, minute: 0) == nil)
    #expect(ReviewTime(hour: 0, minute: -1) == nil)
    let missingHour = try #require(ReviewTime(hour: 2, minute: 30))
    #expect(ReviewTime(pickerValue: missingHour.pickerValue) == missingHour)

    // Exercise the same wall-clock components against standard Foundation
    // calendars. Actual delivery around DST/Focus must be checked on iPhone.
    let parser = ISO8601DateFormatter()
    let cases = [
        ("America/New_York", "2026-03-07T15:00:00Z", "2026-03-08T13:00:00Z"),
        ("America/New_York", "2026-10-31T15:00:00Z", "2026-11-01T14:00:00Z"),
        ("Asia/Ho_Chi_Minh", "2026-03-07T15:00:00Z", "2026-03-08T02:00:00Z"),
    ]
    for (zone, now, expected) in cases {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        let start = try #require(parser.date(from: now))
        let next = calendar.nextDate(after: start, matching: time.components, matchingPolicy: .strict)
        #expect(next == parser.date(from: expected))
    }
}


@Test func dueOnlySchedulesNoEarlierThanTheRealDeadline() throws {
    let zone = try #require(TimeZone(secondsFromGMT: 0))
    let evening = try #require(ReviewTime(hour: 19, minute: 0))
    let formatter = ISO8601DateFormatter()
    let now = try #require(formatter.date(from: "2027-06-12T17:00:00Z"))
    let today = try #require(formatter.date(from: "2027-06-12T19:00:00Z"))
    let tomorrow = try #require(formatter.date(from: "2027-06-13T19:00:00Z"))
    #expect(evening.firstSlot(due: today, now: now, timeZone: zone) == today)
    #expect(evening.firstSlot(due: today.addingTimeInterval(0.1), now: now, timeZone: zone) == tomorrow)
    #expect(evening.firstSlot(due: today.addingTimeInterval(300), now: now, timeZone: zone) == tomorrow)
    #expect(evening.firstSlot(due: today, now: today, timeZone: zone) == tomorrow)
    let local = try #require(TimeZone(identifier: "America/New_York"))
    let missing = try #require(ReviewTime(hour: 2, minute: 30))
    let beforeDST = try #require(formatter.date(from: "2026-03-08T05:00:00Z"))
    let afterDST = try #require(formatter.date(from: "2026-03-09T06:30:00Z"))
    #expect(missing.firstSlot(due: beforeDST, now: beforeDST, timeZone: local) == afterDST)
}

@MainActor
@Test func onlyScheduledReviewsCreateAnOptInOneShot() async throws {
    let store = ReminderMemory()
    let device = ReminderFake()
    let model = ReviewReminderModel(store: store, notifications: device)
    model.setDueOnly(true, english: false)
    #expect(!model.preference.enabled && device.prompts == 0)
    model.setEnabled(true, english: false)
    await model.waitForUpdates()
    #expect(model.phase == .waiting && device.pending == nil && store.preference.dueOnly)
    let due = Date().addingTimeInterval(3600)
    model.updateDeadline(due, english: false)
    await model.waitForUpdates()
    let delivery = try #require(device.pending?.delivery)
    #expect(model.phase == .scheduled && delivery >= due)
    #expect(device.pending?.components.day != nil)
    model.updateDeadline(due, english: false)
    await model.waitForUpdates()
    #expect(device.adds == 1)
    model.updateDeadline(nil, english: false)
    await model.waitForUpdates()
    #expect(model.phase == .waiting && device.pending == nil)
    model.setDueOnly(false, english: true)
    await model.waitForUpdates()
    #expect(device.pending == ReviewReminderRequest(time: .initial, english: true))
    #expect(device.prompts == 0)
}

@Test func legacyReminderKeepsItsDailyPreference() throws {
    let old = Data(#"{"enabled":true,"time":{"hour":18,"minute":20}}"#.utf8)
    let preference = try JSONDecoder().decode(ReviewReminderPreference.self, from: old)
    #expect(preference.enabled && !preference.dueOnly && preference.time.hour == 18)
}
