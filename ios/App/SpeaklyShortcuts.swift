#if !INSTALL_A
import AppIntents
import SpeaklyFeatures

// Siri and Shortcuts entries. Each only opens Speakly at a place; none reads or sends data.

nonisolated struct OpenTodayIntent: AppIntent {
    static var title: LocalizedStringResource { "Mở bài hôm nay" }
    static var description: IntentDescription { IntentDescription("Mở Speakly ở bài luyện nói hôm nay.") }
    static var openAppWhenRun: Bool { true }

    @MainActor func perform() async throws -> some IntentResult {
        StudyShortcutInbox.shared.receive(.today)
        return .result()
    }
}

nonisolated struct OpenFiveMinuteIntent: AppIntent {
    static var title: LocalizedStringResource { "Luyện 5 phút" }
    static var description: IntentDescription { IntentDescription("Mở Buổi 5 phút trong Speakly.") }
    static var openAppWhenRun: Bool { true }

    @MainActor func perform() async throws -> some IntentResult {
        StudyShortcutInbox.shared.receive(.fiveMinute)
        return .result()
    }
}

nonisolated struct OpenReviewIntent: AppIntent {
    static var title: LocalizedStringResource { "Ôn tập" }
    static var description: IntentDescription { IntentDescription("Mở mục Ôn tập của Speakly.") }
    static var openAppWhenRun: Bool { true }

    @MainActor func perform() async throws -> some IntentResult {
        StudyShortcutInbox.shared.receive(.review)
        return .result()
    }
}

nonisolated struct SpeaklyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenFiveMinuteIntent(),
                    phrases: ["Luyện 5 phút với \(.applicationName)", "Practice five minutes in \(.applicationName)"],
                    shortTitle: "Luyện 5 phút", systemImageName: "timer")
        AppShortcut(intent: OpenTodayIntent(),
                    phrases: ["Mở bài hôm nay trong \(.applicationName)", "Open today's lesson in \(.applicationName)"],
                    shortTitle: "Bài hôm nay", systemImageName: "mic")
        AppShortcut(intent: OpenReviewIntent(),
                    phrases: ["Ôn tập với \(.applicationName)", "Review cards in \(.applicationName)"],
                    shortTitle: "Ôn tập", systemImageName: "rectangle.stack")
    }
}
#endif
