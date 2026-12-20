import CaptureBuffer
import Foundation
import SpeaklyCore

// Only the audio tap writes. The consumer copies published PCM in order, at most 100 ms at a time.
final class LiveFrames: @unchecked Sendable {
    private let buffer: OpaquePointer
    private let rate: Int
    init(rate: UInt32) throws {
        guard let storage = sp_live_allocate(rate) else { throw AIFailure(.audio) }
        buffer = storage
        self.rate = min(16_000, Int(rate))
    }
    deinit { sp_retell_release(buffer) }
    func append(_ data: UnsafePointer<Float>, count: UInt32, stride: UInt32) {
        sp_retell_push(buffer, data, count, stride)
    }
    var full: Bool { sp_retell_full(buffer) != 0 }
    func read(after sent: Int) throws -> Data {
        let count = Int(sp_retell_count(buffer)) * 16_000 / rate
        guard sent >= 0, sent <= count, count - sent <= 32_000,
              let bytes = sp_retell_pcm(buffer) else { throw AIFailure(.audio) }
        let stop = min(count, sent + 1600)
        if rate == 16_000 { return Data(bytes: bytes.advanced(by: sent * 2), count: 2 * (stop - sent)) }
        // Low-rate Bluetooth inputs. Keep the absolute frame index across callbacks.
        var data = Data(capacity: 2 * (stop - sent))
        for i in sent..<stop {
            let index = (i * rate / 16_000) * 2
            data.append(bytes[index]); data.append(bytes[index + 1])
        }
        return data
    }
}

#if os(iOS)
import AVFoundation

@MainActor public final class LiveMicrophone {
    private var engine: AVAudioEngine?
    private var frames: LiveFrames?
    private var active = false
    public init() {}

    public func prepare() async throws {
        guard await AVAudioApplication.requestRecordPermission() else { throw AIFailure(.permission) }
        try Task.checkCancellation()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try session.setActive(true)
        active = true
    }

    private nonisolated static func tap(_ frames: LiveFrames) -> AVAudioNodeTapBlock {
        { pcm, _ in
            if let data = pcm.floatChannelData?[0] {
                frames.append(data, count: pcm.frameLength, stride: UInt32(pcm.stride))
            }
        }
    }

    public func start() throws {
        guard active, engine == nil else { throw AIFailure(.cancelled) }
        let next = AVAudioEngine()
        let node = next.inputNode
        let format = node.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.commonFormat == .pcmFormatFloat32,
              (8000...192000).contains(format.sampleRate) else { throw AIFailure(.audio) }
        let capture = try LiveFrames(rate: UInt32(format.sampleRate.rounded()))
        frames = capture
        node.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.tap(capture))
        engine = next
        next.prepare()
        try next.start()
    }

    public func finish() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
    }
    public func close() {
        finish()
        frames = nil
        if active { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        active = false
    }
    public func stream(to input: LiveInput) async throws {
        guard let frames else { throw AIFailure(.audio) }
        var sent = 0
        let limit = ContinuousClock.now.advanced(by: .seconds(45))
        while active {
            try Task.checkCancellation()
            if frames.full || ContinuousClock.now >= limit { finish() }
            let bytes = try frames.read(after: sent)
            if !bytes.isEmpty {
                try await input.appendPCM(bytes, sampleRate: 16_000, channels: 1)
                sent += bytes.count / 2
            } else if engine == nil {
                try await input.finish()
                return
            } else {
                try await Task.sleep(for: .milliseconds(40))
            }
        }
        throw CancellationError()
    }
}
#endif
