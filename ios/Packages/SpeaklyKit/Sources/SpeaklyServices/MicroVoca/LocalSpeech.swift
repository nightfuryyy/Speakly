import Foundation

/// The catalog and inferred speech never leave the device. Serialize predictions off MainActor.
actor LocalSpeech {
    static let shared = LocalSpeech(directory: Bundle.main.bundleURL.appending(path: "MicroVoca"))
    enum Voice: Int { case word = 0, male = 1, female = 4 }
    private let directory: URL
    init(directory: URL) { self.directory = directory }

    #if canImport(CoreML) && arch(arm64)
    private lazy var phones = read("phones", as: [String: [[Int]]].self) ?? [:]
    private lazy var splits = read("splits", as: [String: [[[Int]]]].self) ?? [:]
    private lazy var model = try? VocaModel(directory: directory)
    private let cache = NSCache<NSString, NSData>()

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
        guard !Task.isCancelled, let input = phones[line] else { return nil }
        let voice: Voice = line.contains(where: { $0.isWhitespace }) ? sentence : .word
        let key = "\(voice.rawValue):\(line)" as NSString
        if let hit = cache.object(forKey: key) { return hit as Data }
        guard let model, !Task.isCancelled else { return nil }
        let parts = voice == .female ? splits[line] ?? [input] : [input]
        var samples = [Float]()
        for part in parts {
            guard !Task.isCancelled, let buffer = try? model.render(part, voice: voice.rawValue) else { return nil }
            if !samples.isEmpty { samples.append(contentsOf: repeatElement(0, count: VocaConfig.sampleRate / 10)) }
            samples += buffer
        }
        guard !samples.isEmpty, !Task.isCancelled else { return nil }
        let data = wav(samples)
        cache.totalCostLimit = 4 * 1024 * 1024
        cache.setObject(data as NSData, forKey: key, cost: data.count)
        return data
        #else
        return nil
        #endif
    }
}
