import Foundation

/// The catalog and inferred speech never leave the device. Serialize predictions off MainActor.
public actor LocalSpeech {
    static let shared = LocalSpeech(directory: Bundle.main.bundleURL.appending(path: "MicroVoca"))
    enum Voice: Int { case word = 0, male = 1, female = 4 }
    private let directory: URL
    private let cpuOnly: Bool

    init(directory: URL, cpuOnly: Bool = false) {
        self.directory = directory
        self.cpuOnly = cpuOnly
    }

    /// Only app resources. The actor serializes launch preparation and playback.
    public static func prepareBundledVoice() async {
        #if canImport(CoreML) && arch(arm64)
        await shared.prepare()
        #endif
    }

    #if canImport(CoreML) && arch(arm64)
    private var phones: [String: [[Int]]]?
    private var splits: [String: [[[Int]]]]?
    private var model: VocaModel?
    private var usingCPU = false
    private let cache = NSCache<NSString, NSData>()

    private func prepare() {
        if phones == nil { phones = read("phones", as: [String: [[Int]]].self) }
        if splits == nil { splits = read("splits", as: [String: [[[Int]]]].self) }
        guard model == nil, phones != nil, !Task.isCancelled else { return }
        cache.totalCostLimit = 4 * 1024 * 1024
        usingCPU = cpuOnly
        model = try? VocaModel(directory: directory, cpuOnly: cpuOnly)
        if model == nil && !cpuOnly { loadCPU() }
    }

    private func loadCPU() {
        usingCPU = true
        model = try? VocaModel(directory: directory, cpuOnly: true)
    }

    private func synthesize(_ input: [[Int]], line: String, voice: Voice) throws -> [Float] {
        guard let model else { throw VocaModel.Failure.invalid }
        do {
            return try model.render(input, voice: voice.rawValue)
        } catch VocaModel.Failure.tooLong {
            guard let parts = splits?[line], (2...16).contains(parts.count) else { throw VocaModel.Failure.tooLong }
            var samples = [Float]()
            for part in parts {
                try Task.checkCancellation()
                if !samples.isEmpty { samples.append(contentsOf: repeatElement(0, count: VocaConfig.sampleRate / 10)) }
                samples += try model.render(part, voice: voice.rawValue)
            }
            return samples
        }
    }

    private func read<T: Decodable>(_ name: String, as type: T.Type) -> T? {
        guard let data = try? Data(contentsOf: directory.appending(path: name + ".json")) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    // Mono PCM16 for AVAudioPlayer. Apply playback speed after synthesis so a slow
    // sample uses the same cache entry and cannot overflow the decoder.
    private func wav(_ samples: [Float]) -> Data {
        var result = Data(capacity: 44 + samples.count * 2)
        func put<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { result.append(contentsOf: $0) }
        }
        let bytes = UInt32(samples.count * 2)
        result.append(contentsOf: "RIFF".utf8)
        put(bytes + 36)
        result.append(contentsOf: "WAVEfmt ".utf8)
        put(UInt32(16))
        put(UInt16(1))
        put(UInt16(1))
        put(UInt32(VocaConfig.sampleRate))
        put(UInt32(VocaConfig.sampleRate * 2))
        put(UInt16(2))
        put(UInt16(16))
        result.append(contentsOf: "data".utf8)
        put(bytes)
        let pcm = VocaHost.limitPeak(samples).map { Int16(clamping: Int($0 * 32767)).littleEndian }
        pcm.withUnsafeBytes { result.append(contentsOf: $0) }
        return result
    }
    #endif

    func sample(_ text: String, sentence: Voice) -> Data? {
        #if canImport(CoreML) && arch(arm64)
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !Task.isCancelled, !line.isEmpty, line.utf8.count <= 2048 else { return nil }
        prepare()
        guard let input = phones?[line], !Task.isCancelled else { return nil }
        let voice: Voice = line.contains(where: { $0.isWhitespace }) ? sentence : .word
        let key = "\(voice.rawValue):\(line)" as NSString
        if let hit = cache.object(forKey: key) { return hit as Data }
        guard model != nil else { return nil }
        let samples: [Float]
        do {
            samples = try synthesize(input, line: line, voice: voice)
        } catch is CancellationError {
            return nil
        } catch VocaModel.Failure.tooLong {
            return nil
        } catch {
            guard !Task.isCancelled else { return nil }
            model = nil
            guard !usingCPU else { return nil }
            loadCPU()
            guard let retry = try? synthesize(input, line: line, voice: voice) else { return nil }
            samples = retry
        }
        guard !samples.isEmpty, !Task.isCancelled else { return nil }
        let data = wav(samples)
        cache.setObject(data as NSData, forKey: key, cost: data.count)
        return data
        #else
        return nil
        #endif
    }
}
