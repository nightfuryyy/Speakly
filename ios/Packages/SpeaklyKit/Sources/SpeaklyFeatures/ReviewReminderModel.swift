import Foundation
import Observation
import SpeaklyCore

/// One app-scoped owner for the fixed notification identifier. Actions are
/// coalesced and written by one task so stale permission/add responses cannot
/// recreate a reminder after the learner switches it off.
@Observable @MainActor
public final class ReviewReminderModel {
    public enum Phase: Equatable { case off, checking, scheduled, waiting, blocked, failed }

    public private(set) var preference: ReviewReminderPreference
    public private(set) var phase: Phase
    public private(set) var pendingReview = false

    @ObservationIgnored private let store: any ReviewReminderStore
    @ObservationIgnored private let notifications: any ReviewNotifications
    @ObservationIgnored private var english = false
    @ObservationIgnored private var nextDeadline: Date?
    @ObservationIgnored private var allowPrompt = false
    @ObservationIgnored private var generation: UInt64 = 0
    @ObservationIgnored private var worker: Task<Void, Never>?

    public init(store: any ReviewReminderStore, notifications: any ReviewNotifications) {
        self.store = store
        self.notifications = notifications
        let saved = store.preference
        preference = saved
        phase = saved.enabled ? .checking : .off
    }

    /// Called only by the explicit toggle, never by launch or reconciliation.
    public func setEnabled(_ enabled: Bool, english: Bool) {
        if !enabled {
            generation &+= 1
            turnOff(.off)
            return
        }
        if !preference.enabled { allowPrompt = true }
        preference.enabled = true
        reconcile(english: english)
    }

    public func setTime(_ time: ReviewTime, english: Bool) {
        guard time != preference.time else { return }
        preference.time = time
        // Do not persist true while awaiting the learner's first authorization.
        var saved = store.preference
        saved.time = time
        store.preference = saved
        if preference.enabled { reconcile(english: english) }
    }

    public func setDueOnly(_ dueOnly: Bool, english: Bool) {
        guard preference.dueOnly != dueOnly else { return }
        preference.dueOnly = dueOnly
        var saved = store.preference
        saved.dueOnly = dueOnly
        store.preference = saved
        if preference.enabled { reconcile(english: english) }
    }

    public func updateDeadline(_ date: Date?, english: Bool) {
        guard nextDeadline != date else { return }
        nextDeadline = date
        if preference.enabled && preference.dueOnly { reconcile(english: english) }
    }

    public func receiveReviewTap() {
        if preference.enabled { pendingReview = true }
    }

    public func consumeReviewTap() { pendingReview = false }

    public func reconcile(english: Bool) {
        self.english = english
        generation &+= 1
        guard preference.enabled else {
            // Clean up orphans left by interrupted writes or corrupt settings.
            notifications.cancelReview()
            return
        }
        phase = .checking
        guard worker == nil else { return }
        worker = Task { [weak self] in
            guard let self else { return }
            await self.drain()
        }
    }

    private func turnOff(_ reason: Phase) {
        allowPrompt = false
        preference.enabled = false
        pendingReview = false
        store.preference = preference
        notifications.cancelReview()
        phase = reason
    }

    private func drain() async {
        defer { worker = nil }
        while preference.enabled {
            let ticket = generation
            var permission = await notifications.permission()
            guard ticket == generation else { continue }
            do {
                if permission == .notDetermined && allowPrompt {
                    allowPrompt = false
                    try await notifications.requestPermission()
                    guard ticket == generation else { continue }
                    permission = await notifications.permission()
                    guard ticket == generation else { continue }
                }
                allowPrompt = false
                guard permission == .authorized else {
                    turnOff(.blocked)
                    return
                }
                var delivery: Date?
                if preference.dueOnly {
                    guard let nextDeadline else {
                        notifications.cancelReview()
                        if store.preference != preference { store.preference = preference }
                        phase = .waiting
                        return
                    }
                    guard let slot = preference.time.firstSlot(due: nextDeadline) else {
                        turnOff(.failed)
                        return
                    }
                    delivery = slot
                }
                let request = ReviewReminderRequest(time: preference.time, english: english, delivery: delivery)
                let present = await notifications.contains(request)
                guard ticket == generation else { continue }
                if !present {
                    try await notifications.replace(with: request)
                    guard ticket == generation else { continue }
                    let confirmed = await notifications.contains(request)
                    guard ticket == generation else { continue }
                    guard confirmed else {
                        turnOff(.failed)
                        return
                    }
                }
                let latest = await notifications.permission()
                guard ticket == generation else { continue }
                guard latest == .authorized else {
                    turnOff(.blocked)
                    return
                }
                if store.preference != preference { store.preference = preference }
                phase = .scheduled
                return
            } catch {
                guard ticket == generation else { continue }
                turnOff(.failed)
                return
            }
        }
        // An in-flight add may have completed after the immediate cancellation.
        notifications.cancelReview()
    }

    /// Await the serialized write in tests without using polling or sleeps.
    func waitForUpdates() async {
        await worker?.value
    }
}
