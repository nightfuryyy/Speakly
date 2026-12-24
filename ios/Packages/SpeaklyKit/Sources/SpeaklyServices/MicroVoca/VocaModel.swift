#if canImport(CoreML) && arch(arm64)
// Adapted from tiny-voca-ane under Apache 2.0. Fixed-size Micro Voca, actor-owned models.
import Foundation
import CoreML

protocol VocaRendering {
    func render(_ input: [[Int]], voice: Int) throws -> [Float]
}

final class VocaModel: VocaRendering {
    enum Failure: Error { case invalid, tooLong }
    private let encoder, decoder, vocoder: MLModel

    init(directory: URL, cpuOnly: Bool) throws {
        func load(_ name: String, _ units: MLComputeUnits) throws -> MLModel {
            let configuration = MLModelConfiguration()
            #if targetEnvironment(simulator)
            configuration.computeUnits = .cpuOnly
            #else
            configuration.computeUnits = cpuOnly ? .cpuOnly : units
            #endif
            return try MLModel(contentsOf: directory.appending(path: name + ".mlmodelc"), configuration: configuration)
        }
        encoder = try load("Encoder", .cpuAndNeuralEngine)
        decoder = try load("Decoder", .cpuAndNeuralEngine)
        vocoder = try load("Vocoder", .cpuAndGPU)
    }

    static func output(_ result: MLFeatureProvider, _ name: String) throws -> MLMultiArray {
        guard let array = result.featureValue(for: name)?.multiArrayValue else { throw Failure.invalid }
        return array
    }

    func render(_ input: [[Int]], voice: Int) throws -> [Float] {
        guard input.count == 2 else { throw Failure.invalid }
        let tokens = input[0], stress = input[1]
        let n = tokens.count
        guard n > 0, stress.count == n, stress.allSatisfy({ (0...2).contains($0) }) else { throw Failure.invalid }
        guard tokens.allSatisfy({ (0..<VocaConfig.vocabSize).contains($0) }) else { throw Failure.invalid }
        guard VocaConfig.speakers.indices.contains(voice) else { throw Failure.invalid }
        let size = VocaConfig.maxTokens, length = VocaConfig.maxFrames
        guard n <= size else { throw Failure.tooLong }

        // Encoder: ids as fp16 (exact for small integers), padded at the end.
        let voiceInput = try VocaArrays.half([1]) { $0[0] = Float16(voice) }
        let encoderInputs: [String: Any] = [
            "tokens": try VocaArrays.half([1, size]) { b in for i in 0..<n { b[i] = Float16(tokens[i]) } },
            "stress": try VocaArrays.half([1, size]) { b in for i in 0..<n { b[i] = Float16(stress[i]) } },
            "voice": voiceInput,
            "token_mask": try VocaArrays.half([1, size]) { b in for i in 0..<n { b[i] = 1 } },
        ]
        let encoded = try encoder.prediction(from: MLDictionaryFeatureProvider(dictionary: encoderInputs))

        // VocaHost: durations, frame expansion, decoder inputs.
        let hidden = try VocaArrays.rows(Self.output(encoded, "hidden"), length: n)       // [128][n]
        let raw = try VocaArrays.rows(Self.output(encoded, "duration"), length: n)        // [2][n]
        guard raw.count == 2 * n, hidden.count == VocaConfig.channels * n,
              hidden.allSatisfy({ abs($0) <= Float(Float16.greatestFiniteMagnitude) }) else { throw Failure.invalid }
        let durations = VocaHost.durations(raw0: Array(raw[0..<n]), raw1: Array(raw[n..<(2 * n)]), tokens: tokens, speed: 1)
        let frames = durations.reduce(0, +)
        guard frames > 0 else { throw Failure.invalid }
        // Reserve headroom for duration rounding across devices.
        guard frames <= length - 16 else { throw Failure.tooLong }
        let owner = VocaHost.owners(durations)
        let position = VocaHost.positions(durations)
        let channels = hidden.count / n
        let decoderInputs: [String: Any] = [
            "frames": try VocaArrays.half([1, channels, 1, length]) { b in
                for c in 0..<channels {
                    for t in 0..<frames { b[c * length + t] = Float16(hidden[c * n + owner[t]]) }
                }
            },
            "position": try VocaArrays.half([1, 3, 1, length]) { b in
                for t in 0..<frames {
                    b[t] = Float16(position.relative[t])
                    b[length + t] = Float16(position.complement[t])
                    b[2 * length + t] = Float16(position.length[t])
                }
            },
            "voice": voiceInput,
            "frame_mask": try VocaArrays.half([1, length]) { b in for t in 0..<frames { b[t] = 1 } },
            "vowel_mask": try VocaArrays.half([1, length]) { b in for t in 0..<frames { b[t] = VocaConfig.vowelTokens[tokens[owner[t]]] ? 1 : 0 } },
            "pitch_range": try VocaArrays.half([1]) { $0[0] = 1 },
        ]

        try Task.checkCancellation()
        let decoded = try decoder.prediction(from: MLDictionaryFeatureProvider(dictionary: decoderInputs))

        let pitch = try VocaArrays.rows(Self.output(decoded, "pitch"), length: frames)
        let harmonic = try VocaArrays.rows(Self.output(decoded, "harmonic"), length: frames)
        let noiseParams = try VocaArrays.rows(Self.output(decoded, "noise_params"), length: frames)
        guard pitch.count == frames, harmonic.count == 98 * frames, noiseParams.count == 36 * frames else { throw Failure.invalid }
        let f0 = VocaHost.f0(pitch: pitch, shift: 0)

        let samples = frames * VocaConfig.hop
        let pulses = VocaHost.pulseTrain(f0: f0)
        let noise = VocaHost.noise(samples: samples, seed: 0)
        guard noise.count == samples else { throw Failure.invalid }

        let vocoderInputs: [String: Any] = [
            "harmonic": try VocaArrays.float([1, harmonic.count / frames, frames], harmonic),
            "noise_params": try VocaArrays.float([1, noiseParams.count / frames, frames], noiseParams),
            "pulses": try VocaArrays.float([1, samples], pulses),
            "noise": try VocaArrays.float([1, samples], noise),
        ]
        try Task.checkCancellation()
        let voiced = try vocoder.prediction(from: MLDictionaryFeatureProvider(dictionary: vocoderInputs))
        let audio = try VocaArrays.rows(Self.output(voiced, "audio"))

        guard audio.count == samples, audio.allSatisfy(\.isFinite),
              audio.contains(where: { abs($0) > 0.001 }) else { throw Failure.invalid }
        return audio
    }
}
#endif
