#if os(iOS)
import Accessibility
import Observation
import SpeaklyDesign
import SwiftUI
import UIKit

/// Lets a sheet ask before its Done button drops work that exists only on screen.
/// The sheet puts one guard in the environment; screens inside report through `guardsExit`.
@MainActor @Observable
public final class StudyExitGuard {
    fileprivate final class Entry { var active = false, held = false }
    private struct Slot { weak var entry: Entry? }

    // Weak: a screen that has been popped no longer has anything to protect.
    @ObservationIgnored private var slots: [Slot] = []

    /// Outer dismissal modifiers win over inner ones, so the sheet applies one combined value.
    fileprivate private(set) var blocksSwipe = false
    /// The learner agreed to drop this work: screens must not finish or count it while closing.
    private(set) var discarding = false

    public init() {}

    fileprivate func discard() { discarding = true }

    /// Read when the learner taps Done, not while drawing.
    public var hasUnsavedWork: Bool { slots.contains { $0.entry?.active == true } }

    fileprivate func update(_ entry: Entry, active: Bool, held: Bool) {
        entry.active = active
        entry.held = held
        slots.removeAll { $0.entry == nil }
        if !slots.contains(where: { $0.entry === entry }) { slots.append(Slot(entry: entry)) }
        let blocked = slots.contains { $0.entry?.active == true || $0.entry?.held == true }
        if blocksSwipe != blocked { blocksSwipe = blocked }
    }
}

private struct ExitGuarded: ViewModifier {
    let active: Bool
    let held: Bool
    let whileCovered: Bool
    @Environment(StudyExitGuard.self) private var exit: StudyExitGuard?
    @State private var entry = StudyExitGuard.Entry()

    func body(content: Content) -> some View {
        content
            .interactiveDismissDisabled(active || held)
            .onAppear { exit?.update(entry, active: active, held: held) }
            .onChange(of: active) { _, value in exit?.update(entry, active: value, held: held) }
            .onChange(of: held) { _, value in exit?.update(entry, active: active, held: value) }
            .onDisappear { if !whileCovered { exit?.update(entry, active: false, held: false) } }
    }
}

public extension View {
    /// Blocks swipe-to-dismiss and marks the enclosing sheet while this screen holds work
    /// that leaving would discard. `blockingSwipe` stops a stray swipe without making Done ask.
    /// `whileCovered` keeps the mark when a child is pushed on top.
    func guardsExit(when active: Bool, blockingSwipe held: Bool = false, whileCovered: Bool = false) -> some View {
        modifier(ExitGuarded(active: active, held: held, whileCovered: whileCovered))
    }
}

/// One question for every sheet whose Done button could drop typed or generated work.
public struct SheetExitPrompt: ViewModifier {
    private let exit: StudyExitGuard
    private let english: Bool
    private let blocked: Bool
    @Binding private var asking: Bool
    private let leave: () -> Void

    /// `blocked` adds the sheet's own reason to refuse a swipe, such as a save in progress.
    public init(exit: StudyExitGuard, english: Bool, blocked: Bool = false, asking: Binding<Bool>,
                leave: @escaping () -> Void) {
        self.exit = exit
        self.english = english
        self.blocked = blocked
        _asking = asking
        self.leave = leave
    }

    public func body(content: Content) -> some View {
        content
            .environment(exit)
            .interactiveDismissDisabled(blocked || exit.blocksSwipe)
            .alert(english ? "Close and discard unsaved work?" : "Đóng và bỏ phần chưa lưu?", isPresented: $asking) {
                Button(english ? "Close and discard" : "Đóng và bỏ", role: .destructive) {
                    exit.discard()
                    leave()
                }
                    .accessibilityIdentifier("practice.shortcut.discard")
                Button(english ? "Stay" : "Ở lại", role: .cancel) {}
            } message: {
                Text(english ? "Answers, captions or a new exercise on this screen exist only while it is open."
                             : "Câu trả lời, phụ đề hoặc bài vừa tạo ở màn này chỉ có trong lần mở hiện tại.")
            }
    }
}

/// The way forward after a denied microphone or speech permission.
public struct OpenAppSettingsButton: View {
    private let english: Bool
    private let identifier: String
    @Environment(\.openURL) private var openURL

    public init(english: Bool, identifier: String) {
        self.english = english
        self.identifier = identifier
    }

    public var body: some View {
        if let settings = URL(string: UIApplication.openSettingsURLString) {
            Button(english ? "Open Settings" : "Mở Cài đặt") { openURL(settings) }
                .buttonStyle(SpeaklySecondaryButtonStyle())
                .accessibilityIdentifier(identifier)
        }
    }
}

/// Results replace the control that VoiceOver was on; say them instead of leaving silence.
@MainActor public func announceResult(_ message: String) {
    AccessibilityNotification.Announcement(message).post()
}
#endif
