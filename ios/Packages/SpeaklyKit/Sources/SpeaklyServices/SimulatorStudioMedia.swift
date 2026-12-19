#if DEBUG && targetEnvironment(simulator) && !INSTALL_A
import Foundation
import SpeaklyCore

/// Only used in Studio fixture runs. No external media, key, device audio session or microphone.
enum StudioAudioFixtureData {
    static let dictation = ["The train leaves at noon.", "We waited beside the station clock."]
    static let dictationVI = ["Chuyến tàu khởi hành lúc giữa trưa.", "Chúng tôi đợi cạnh đồng hồ nhà ga."]
    static let lyrics = ["Start the day at noon", "Take the bus with me", "Close the shop at night", "Walk back home with me"]
    static let lyricsVI = ["Bắt đầu ngày mới lúc giữa trưa", "Cùng tôi bắt xe buýt",
                           "Đóng cửa hàng khi trời tối", "Cùng tôi đi bộ về nhà"]
    static let notes = [[60, 62, 64, 67], [60, 64, 67, 69], [67, 65, 64, 62], [60, 64, 62, 60]]
    static let blanks = [2, 2, 2, 2]

    static func optedIn(_ arguments: [String]) -> Bool {
        guard arguments.contains("-uiTesting"), arguments.contains("-mockStudio"),
              arguments.contains("-mockStudioAudio"), !arguments.contains("-mockStudioNoKey"),
              !arguments.contains("-mockRecording"), !arguments.contains("-exerciseVoiceControls"),
              let offset = arguments.firstIndex(of: "-fixtureRun"), arguments.indices.contains(offset + 1)
        else { return false }
        return UUID(uuidString: arguments[offset + 1]) != nil
    }
}

private actor SimulatorBackingValidator {
    func validate(_ score: MediaMelody, line: Int?) throws {
        guard line == nil, score.bpm == 96, score.rows == StudioAudioFixtureData.notes,
              score.lineStarts == [0, 2.5, 5, 7.5] else { throw PracticeError.content }
        let bytes = try score.wave()
        guard bytes.count == 320_044,
              bytes.prefix(4).elementsEqual("RIFF".utf8),
              bytes.dropFirst(8).prefix(4).elementsEqual("WAVE".utf8),
              bytes.dropFirst(36).prefix(4).elementsEqual("data".utf8),
              bytes.dropFirst(44).contains(where: { $0 != 0 }) else {
            throw PracticeError.content
        }
    }
}

/// Playback events are synthetic; the backing score is rendered and verified in memory.
@MainActor
public final class SimulatorStudioMedia: MediaPracticeService {
    private let worker = SimulatorBackingValidator()
    private var playbackNeedsStop = false
    private var backingRequests = 0
    private var requestsForFirstLyric = 0

    private init() {}

    public static func make(arguments: [String]) -> (any MediaPracticeService)? {
        guard StudioAudioFixtureData.optedIn(arguments) else { return nil }
        return SimulatorStudioMedia()
    }

    public func load() async throws -> MediaLibrary {
        throw PracticeError.unavailable
    }

    public func play(_ sound: MediaSound, speed: Double) async throws {
        guard !playbackNeedsStop else { throw PracticeError.interrupted }
        try Task.checkCancellation()
        switch sound {
        case .melody(let score, let line):
            guard speed == 1 else { throw PracticeError.content }
            // Like an independent player, this remains active across cancellation
            // of the task unless the view calls the service's explicit stop().
            playbackNeedsStop = true
            backingRequests += 1
            let seconds = backingRequests == 1 ? 4 : 20
            do {
                try await worker.validate(score, line: line)
                try await Task.sleep(for: .seconds(seconds))
                playbackNeedsStop = false
            } catch {
                if !Task.isCancelled { playbackNeedsStop = false }
                throw error
            }
        case .speak(let phrase):
            // Item two is the only topic sample accepted. If an old selection or the
            // word/translation is sent instead of the English sentence, fail closed.
            if phrase == "We are on the same page now." {
                guard speed == 1 else { throw PracticeError.content }
                playbackNeedsStop = true
                try await Task.sleep(for: .seconds(40))
                playbackNeedsStop = false
                return
            }
            if phrase == "on the same page" {
                guard speed == 0.9 else { throw PracticeError.content }
                try await Task.sleep(for: .seconds(3))
                return
            }
            guard speed == 1 else { throw PracticeError.content }
            guard StudioAudioFixtureData.dictation.contains(phrase) ||
                StudioAudioFixtureData.lyrics.contains(phrase) else { throw PracticeError.content }
            if phrase == StudioAudioFixtureData.lyrics[0] {
                requestsForFirstLyric += 1
                if requestsForFirstLyric == 1 { throw PracticeError.unavailable }
            }
            // Dictation tests explicitly stop. Lyric retry must end normally.
            let seconds = StudioAudioFixtureData.dictation.contains(phrase) ? 20 : 4
            try await Task.sleep(for: .seconds(seconds))
        }
    }

    public func stop() {
        playbackNeedsStop = false
    }
}
#endif
