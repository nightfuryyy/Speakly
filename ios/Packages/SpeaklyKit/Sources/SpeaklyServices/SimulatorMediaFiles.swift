#if DEBUG && os(iOS) && targetEnvironment(simulator)
import Foundation
import SpeaklyCore

/// Generates deterministic, app-owned fixtures. No system file picker, user files or network.
public enum SimulatorMediaFiles {
    public static var root: URL? {
        let args = ProcessInfo.processInfo.arguments
        let runs = args.indices.filter { args[$0] == "-fixtureRun" }
        guard args.contains("-uiTesting"), args.contains("-mediaFilesFixture"), runs.count == 1,
              let index = runs.first, args.indices.contains(index + 1),
              let run = UUID(uuidString: args[index + 1]) else { return nil }
        return URL.temporaryDirectory.appendingPathComponent("speakly-ui-media-fixture-" + run.uuidString,
                                                              isDirectory: true)
    }

    public static func pickerResult(_ option: SimulatorMediaChoice) async throws -> URL {
        guard let root else { throw LocalTrackError.invalidFile }
        return try await Writer().make(option, root: root)
    }

    /// Arrange one synthetic, colliding catalog entry for a cold-restore UI test.
    /// The learner route still queries, resolves and opens both real persisted sources.
    public static func seedMatchingSavedVideo() async throws -> Bool {
        let args = ProcessInfo.processInfo.arguments
        guard root != nil, args.filter({ $0 == "-mediaCompareSourceFixture" }).count == 1 else { return false }
        let video = "QATest05678"
        if try await MediaShelf.shared.all().contains(where: { $0.videoID == video }) { return false }
        let text = """
        WEBVTT

        03:32.000 --> 03:34.000
        Another video preserved on this device.

        03:41.000 --> 03:44.000
        This line is nearby in time but not contiguous.
        """
        let captions = try YouTubeCaptions(data: Data(text.utf8))
        let source = try MediaShelfSource(id: UUID(), title: "YouTube · " + video, videoID: video,
                                         cues: captions.cues, selection: 0, offset: 0)
        try Task.checkCancellation()
        try await MediaShelf.shared.save(source)
        return true
    }

    private actor Writer {
        func make(_ option: SimulatorMediaChoice, root: URL) throws -> URL {
            try Task.checkCancellation()
            let inputs = root.appendingPathComponent("Inputs", isDirectory: true)
            try FileManager.default.createDirectory(at: inputs, withIntermediateDirectories: true)
            let url = inputs.appendingPathComponent(UUID().uuidString + (option == .wave ? ".wav" : ".vtt"))
            switch option {
            case .wave:
                let score = MediaMelody(bpm: 60, rows: [[64, 67, 69, 0, 72, 0]])
                try score.wave().write(to: url, options: .atomic)
            case .localVTT:
                let text = """
                WEBVTT

                00:00.300 --> 00:01.400
                The blue parcel arrived this morning.

                00:01.550 --> 00:03.100
                Please leave it beside the green notebook.
                """
                try Data(text.utf8).write(to: url, options: .atomic)
            case .lateVTT:
                let text = """
                WEBVTT

                00:05.000 --> 00:09.000
                Could you meet me at the north entrance?

                00:09.400 --> 00:17.000
                Yes, I will bring the spare jacket from the station.

                02:03.000 --> 02:07.200
                This is the first line of the late appointment.

                02:07.450 --> 02:11.900
                We could move your interview to next Tuesday morning.

                02:11.950 --> 02:18.000
                Thank you, I'll bring the application with me.

                02:23.500 --> 02:27.300
                This standalone caption is separate from the appointment.
                """
                try Data(text.utf8).write(to: url, options: .atomic)
            case .shortVTT:
                let text = """
                WEBVTT

                02:03.000 --> 02:05.000
                The short fixture keeps every original line.

                02:11.000 --> 02:14.000
                This line is nearby in time but not contiguous.
                """
                try Data(text.utf8).write(to: url, options: .atomic)
            case .oversized:
                try Data().write(to: url, options: .atomic)
                // Exercise the real byte limit without allocating a multi-megabyte fixture.
                let file = try FileHandle(forWritingTo: url)
                defer { try? file.close() }
                try file.truncate(atOffset: UInt64(LocalTrack.subtitleBytes + 1))
            }
            try Task.checkCancellation()
            return url
        }
    }
}

extension DeviceLocalMediaService: SimulatorLocalMediaFiles {
    public var fixtureAvailable: Bool { SimulatorMediaFiles.root != nil }

    public func fixtureURL(_ option: SimulatorMediaChoice) async throws -> URL {
        try await SimulatorMediaFiles.pickerResult(option)
    }
}
#endif
