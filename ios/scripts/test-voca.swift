import Foundation
import AVFoundation
import CoreML

private struct TestRenderer: VocaRendering {
    let fail: Bool
    func render(_ input: [[Int]], voice: Int) throws -> [Float] {
        if fail { throw CheckVoca.Failure.retry }
        return [0, 0.5, 0]
    }
}

private final class LoadRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var attempts: [Bool] = []
    var history: [Bool] { lock.withLock { attempts } }
    func make(cpu: Bool) -> TestRenderer {
        lock.withLock {
            attempts.append(cpu)
            return TestRenderer(fail: attempts.count == 1)
        }
    }
}

@main
struct CheckVoca {
    enum Failure: Error { case audio, coverage, fallback, tensor, retry, slow }

    static func reject(_ operation: () throws -> Void) throws {
        do { try operation() } catch VocaModel.Failure.invalid { return }
        throw Failure.tensor
    }

    static func validateBuffers() throws {
        let ints = try MLMultiArray(shape: [1, 4], dataType: .int32)
        try reject { _ = try VocaArrays.rows(ints) }
        let array = try VocaArrays.float([2, 2], [1, 2, 3, 4])
        guard try VocaArrays.rows(array, length: 1) == [1, 3] else { throw Failure.tensor }
        try reject { _ = try VocaArrays.rows(array, length: 3) }
        try reject { _ = try VocaArrays.float([1], [1, 2]) }
        try reject { _ = try VocaArrays.float([], []) }
        try reject { _ = try VocaArrays.float([1], [.nan]) }
        try reject { _ = try VocaArrays.float([Int.max, 2], []) }
    }

    static func recovery(_ directory: URL) async throws {
        let files = FileManager.default
        let folder = files.temporaryDirectory.appending(path: UUID().uuidString)
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: folder) }
        for name in ["phones.json", "splits.json"] {
            try files.copyItem(at: directory.appending(path: name), to: folder.appending(path: name))
        }
        let engine = LocalSpeech(directory: folder, cpuOnly: true)
        guard await engine.sample("ship", sentence: .male) == nil else { throw Failure.retry }
        for name in ["Encoder.mlmodelc", "Decoder.mlmodelc", "Vocoder.mlmodelc"] {
            try files.copyItem(at: directory.appending(path: name), to: folder.appending(path: name))
        }
        try await Task.sleep(for: .milliseconds(1100))
        guard let recovered = await engine.sample("ship", sentence: .male),
              recovered == (await LocalSpeech(directory: directory, cpuOnly: true).sample("ship", sentence: .female))
        else { throw Failure.retry }
    }

    static func acceleratorRecovery(_ directory: URL) async throws {
        let recorder = LoadRecorder()
        let engine = LocalSpeech(directory: directory) { _, cpu in recorder.make(cpu: cpu) }
        guard await engine.sample("unknown CLI input", sentence: .male) == nil, recorder.history.isEmpty,
              await engine.sample("ship", sentence: .male) != nil, recorder.history == [false, true]
        else { throw Failure.fallback }
        await engine.prepareForForeground()
        guard await engine.sample("sheep", sentence: .male) != nil, recorder.history == [false, true, false]
        else { throw Failure.fallback }
    }

    /// The first load after an install must not leave a learner waiting in silence.
    static func slowFirstLoad(_ directory: URL) async throws {
        let engine = LocalSpeech(directory: directory) { _, _ in
            Thread.sleep(forTimeInterval: 1.5)
            return TestRenderer(fail: false)
        }
        let clock = ContinuousClock()
        let start = clock.now
        guard await engine.sample("ship", sentence: .male, within: .milliseconds(200)) == nil,
              start.duration(to: clock.now) < .seconds(1) else { throw Failure.slow }
        // Waits for the same load, which was not thrown away.
        guard await engine.sample("ship", sentence: .male, within: .seconds(20)) != nil,
              start.duration(to: clock.now) < .milliseconds(2900) else { throw Failure.slow }
    }

    static func main() async throws {
        let directory = URL(filePath: CommandLine.arguments[1])
        try validateBuffers()
        try await recovery(directory)
        try await acceleratorRecovery(directory)
        try await slowFirstLoad(directory)
        let data = try Data(contentsOf: directory.appending(path: "phones.json"))
        let table = try JSONDecoder().decode([String: [[Int]]].self, from: data)
        for cpuOnly in [false, true] {
            guard !table.isEmpty, await LocalSpeech(directory: directory).sample("unknown CLI input", sentence: .male) == nil else {
                throw Failure.coverage
            }
            let engine = LocalSpeech(directory: directory, cpuOnly: cpuOnly)
            await engine.prepareForForeground()
            for voice in [LocalSpeech.Voice.word, .male, .female] {
                var count = 0
                var durations: [Double] = []
                let clock = ContinuousClock()
                for text in table.keys.sorted() {
                    guard text.contains(where: { $0.isWhitespace }) == (voice != .word) else { continue }
                    let start = clock.now
                    guard let audio = await engine.sample(text, sentence: voice) else { throw Failure.audio }
                    let elapsed = start.duration(to: clock.now).components
                    durations.append(Double(elapsed.seconds) * 1e3 + Double(elapsed.attoseconds) / 1e15)
                    guard audio.count > 44, audio == (await engine.sample(text, sentence: voice)) else { throw Failure.audio }
                    let player = try AVAudioPlayer(data: audio)
                    guard player.duration > 0, player.format.sampleRate == 24000, player.numberOfChannels == 1 else {
                        throw Failure.audio
                    }
                    count += 1
                }
                guard count > 0 else { throw Failure.coverage }
                durations.sort()
                print("Validated \(count), voice \(voice.rawValue), CPU only \(cpuOnly), median \(durations[count / 2]) ms, p95 \(durations[count * 95 / 100]) ms")
            }
            guard let word = await engine.sample("ship", sentence: .male),
                  word == (await engine.sample("ship", sentence: .female)),
                  let male = await engine.sample("Could you make it less sweet?", sentence: .male),
                  let female = await engine.sample("Could you make it less sweet?", sentence: .female),
                  male != female else { throw Failure.fallback }
        }
    }
}
