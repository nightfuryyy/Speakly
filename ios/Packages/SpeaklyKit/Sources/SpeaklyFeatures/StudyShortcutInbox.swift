import Observation

/// Places a Siri or Shortcuts action can open. No learner data travels with them.
public enum StudyShortcut: String, CaseIterable, Sendable {
    case today, fiveMinute, review
}

/// Holds the latest shortcut until navigation is idle; the screen decides when to open it,
/// so a shortcut never interrupts a recording, an import or an open sheet.
@MainActor @Observable
public final class StudyShortcutInbox {
    public static let shared = StudyShortcutInbox()
    public private(set) var pending: StudyShortcut?

    public init() {}

    /// The most recent request wins.
    public func receive(_ shortcut: StudyShortcut) { pending = shortcut }

    public func consume() -> StudyShortcut? {
        defer { pending = nil }
        return pending
    }
}
