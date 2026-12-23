import Foundation
import AVFoundation

@main
struct CheckVoca {
    enum Failure: Error { case audio, coverage, fallback }
    static func main() async throws {
        let directory = URL(filePath: CommandLine.arguments[1])
        let engine = LocalSpeech(directory: directory)
        let data = try Data(contentsOf: directory.appending(path: "phones.json"))
        let table = try JSONDecoder().decode([String: [[Int]]].self, from: data)
        guard table.count >= 569, await engine.sample("unknown CLI input", sentence: .male) == nil else {
            throw Failure.coverage
        }
        for voice in [LocalSpeech.Voice.male, .female] {
            var count = 0
            for text in table.keys.sorted() {
                guard let audio = await engine.sample(text, sentence: voice),
                      audio.count > 44, audio == (await engine.sample(text, sentence: voice)) else { throw Failure.audio }
                let player = try AVAudioPlayer(data: audio)
                guard player.duration > 0, player.format.sampleRate == 24000, player.numberOfChannels == 1 else {
                    throw Failure.audio
                }
                count += 1
            }
            print("Validated \(count) catalog entries, sentence voice \(voice.rawValue)")
        }
        guard let word = await engine.sample("ship", sentence: .male),
              word == (await engine.sample("ship", sentence: .female)),
              let male = await engine.sample("Could you make it less sweet?", sentence: .male),
              let female = await engine.sample("Could you make it less sweet?", sentence: .female),
              male != female else { throw Failure.fallback }
    }
}
