import Foundation
import AVFoundation
import CoreML

@main
struct CheckVoca {
    enum Failure: Error { case audio, coverage, fallback, tensor, retry }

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
        guard let recovered = await engine.sample("ship", sentence: .male),
              recovered == (await LocalSpeech(directory: directory, cpuOnly: true).sample("ship", sentence: .female))
        else { throw Failure.retry }
    }

    static func main() async throws {
        let directory = URL(filePath: CommandLine.arguments[1])
        try validateBuffers()
        try await recovery(directory)
        let data = try Data(contentsOf: directory.appending(path: "phones.json"))
        let table = try JSONDecoder().decode([String: [[Int]]].self, from: data)
        for cpuOnly in [false, true] {
            guard !table.isEmpty, await LocalSpeech(directory: directory).sample("unknown CLI input", sentence: .male) == nil else {
                throw Failure.coverage
            }
            for voice in [LocalSpeech.Voice.male, .female] {
                let engine = LocalSpeech(directory: directory, cpuOnly: cpuOnly)
                var count = 0
                var durations: [Double] = []
                let clock = ContinuousClock()
                for text in table.keys.sorted() {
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
                durations.sort()
                print("Validated \(count), voice \(voice.rawValue), CPU only \(cpuOnly), median \(durations[count / 2]) ms, p95 \(durations[count * 95 / 100]) ms")
            }
            let engine = LocalSpeech(directory: directory, cpuOnly: cpuOnly)
            guard let word = await engine.sample("ship", sentence: .male),
                  word == (await engine.sample("ship", sentence: .female)),
                  let male = await engine.sample("Could you make it less sweet?", sentence: .male),
                  let female = await engine.sample("Could you make it less sweet?", sentence: .female),
                  male != female else { throw Failure.fallback }
        }
    }
}
