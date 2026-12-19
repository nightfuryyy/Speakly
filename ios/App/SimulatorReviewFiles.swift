#if DEBUG && targetEnvironment(simulator) && !INSTALL_A
import Foundation
import SpeaklyCore
import SpeaklyServices

enum SimulatorReviewFiles {
    /// A synthetic picker; real Files remains the default, even in a debug build.
    enum Choice: Equatable { case valid, invalid, canceled }

    static var run: UUID? {
        let args = ProcessInfo.processInfo.arguments
        guard args.contains("-uiTesting"), args.contains("-reviewFilesFixture"),
              let offset = args.firstIndex(of: "-fixtureRun"), args.indices.contains(offset + 1)
        else { return nil }
        return UUID(uuidString: args[offset + 1])
    }

    static var largeText: Bool {
        run != nil && ProcessInfo.processInfo.arguments.contains("-reviewFixtureLargeText")
    }

    /// Install only into a fresh, UUID-isolated Simulator test directory. The
    /// production store reads this previous generation and observes a missing current one.
    static func installRecoveredBookmarks(in studyDirectory: URL) {
        guard let run, ProcessInfo.processInfo.arguments.contains("-reviewFixtureRecoveredBookmarks"),
              studyDirectory.lastPathComponent == run.uuidString,
              studyDirectory.deletingLastPathComponent().lastPathComponent == "Smoke" else { return }
        let folder = studyDirectory.appendingPathComponent("SpeaklyReview-v1", isDirectory: true)
        let manager = FileManager.default
        guard !manager.fileExists(atPath: folder.path) else { return }
        do {
            let previous = UUID().uuidString
            let missing = UUID().uuidString
            var study = WebStudyBackup()
            try study.setGroup("speakly-stars", value: ["0-1"])
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            try study.export().write(to: folder.appendingPathComponent(previous + ".json"), options: .atomic)
            let index = try JSONSerialization.data(withJSONObject: [
                "version": 1, "current": missing, "previous": previous
            ])
            try index.write(to: folder.appendingPathComponent("index.json"), options: .atomic)
        } catch {
            // An unseeded fixture fails the UI assertions; never touch another directory to compensate.
        }
    }

    /// Exercise the production snapshot-open error without touching any other learner directory.
    static func installUnreadableSnapshot(in studyDirectory: URL) {
        guard let run, ProcessInfo.processInfo.arguments.contains("-reviewFixtureUnreadableSnapshot"),
              studyDirectory.lastPathComponent == run.uuidString,
              studyDirectory.deletingLastPathComponent().lastPathComponent == "Smoke" else { return }
        let folder = studyDirectory.appendingPathComponent("SpeaklyReview-v1", isDirectory: true)
        let manager = FileManager.default
        guard !manager.fileExists(atPath: folder.path) else { return }
        do {
            try manager.createDirectory(at: folder, withIntermediateDirectories: true)
            let index = try JSONSerialization.data(withJSONObject: ["version": 2, "current": run.uuidString])
            try index.write(to: folder.appendingPathComponent("index.json"), options: .atomic)
        } catch {
            // The test must observe the real open failure, not simulate success if seeding failed.
        }
    }

    private static func directory() throws -> URL {
        guard let run else { throw ReviewDataError.invalidDocument }
        let sandbox = FileManager.default.temporaryDirectory
            .appendingPathComponent("speakly-ui-review-fixture-" + run.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: sandbox, withIntermediateDirectories: true)
        return sandbox
    }

    static func input(kind: ReviewTransferKind, choice: Choice) throws -> URL {
        let root = try directory()
        let bytes: String
        switch choice {
        case .invalid:
            bytes = #"{"format":"speakly-backup-1","data":{"speakly-rate":true}}"#
        case .canceled:
            throw CancellationError()
        case .valid:
            switch kind {
            case .study:
                bytes = """
                {"format":"speakly-backup-1","data":{
                  "speakly-stars":["0-1"],"speakly-rate":1.25,
                  "speakly-interview-profile":{"trackId":"general","currentJob":"Synthetic job","remember":true},
                  "unsupported-fixture":"skip this"
                }}
                """
            case .flashcards:
                bytes = """
                {"format":"speakly-cards-1","cards":[{"id":"fixture-card","front":"Night train","back":"Tàu đêm"}],
                 "schedule":{"fixture-card":{"days":3,"dueAt":1700000000000}}}
                """
            }
        }
        let file = root.appendingPathComponent("input-" + UUID().uuidString + ".json")
        try Data(bytes.utf8).write(to: file, options: .atomic)
        return file
    }

    static func outputSummary(_ data: Data) throws -> String {
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        if object?["format"] as? String == "speakly-cards-1" {
            var verified = ReviewDeck()
            _ = try verified.mergeCards(data, starterIDs: [])
            return "cards=\(verified.cards.count)"
        }
        let verified = try WebStudyBackup.read(data, includeProfile: true)
        let stars = try verified.group("speakly-stars", as: [String].self)?.joined(separator: ",") ?? "-"
        let rate = try verified.group("speakly-rate", as: Double.self).map { String($0) } ?? "-"
        let profile = verified.includedGroups.contains(WebStudyBackup.interviewProfileGroup)
        // Preset fixtures only. Never display arbitrary user data from the real shelf in this seam.
        let listedStars = ["0-0", "0-1", "-"].contains(stars) ? stars : "other"
        return "stars=\(listedStars) rate=\(rate) profile=\(profile ? "included" : "excluded")"
    }

    static func write(_ data: Data) throws -> URL {
        let path = try directory().appendingPathComponent("output-" + UUID().uuidString + ".json")
        try data.write(to: path, options: .atomic)
        guard try Data(contentsOf: path) == data else { throw ReviewDataError.unreadableSnapshot }
        return path
    }
}
#endif
