#if os(iOS)
import AVFoundation
import CryptoKit
import Foundation
import SpeaklyCore

// Each picker result is coordinated once. Coordinator.cancel may be called from another
// thread; all reads and writes are otherwise confined to the importing actor.
private final class MediaRead: @unchecked Sendable {
    private let coordinator = NSFileCoordinator(filePresenter: nil)
    func cancel() { coordinator.cancel() }

    func read(from url: URL, limit: Int, into destination: URL? = nil) throws -> (bytes: Data, digest: String) {
        guard url.isFileURL, url.host?.isEmpty != false, url.query == nil, url.fragment == nil else {
            throw LocalTrackError.invalidFile
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        try Task.checkCancellation()
        var issue: NSError?
        var outcome: Result<(bytes: Data, digest: String), Error>?
        coordinator.coordinate(readingItemAt: url, options: .withoutChanges, error: &issue) { source in
            outcome = Result { try Self.copy(source, to: destination, limit: limit) }
        }
        try Task.checkCancellation()
        guard issue == nil, let outcome else { throw LocalTrackError.invalidFile }
        return try outcome.get()
    }

    private static func copy(_ source: URL, to destination: URL?, limit: Int) throws -> (bytes: Data, digest: String) {
        let attrs = try source.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard attrs.isRegularFile == true, attrs.isSymbolicLink != true else { throw LocalTrackError.invalidFile }
        if let size = attrs.fileSize, size > limit { throw LocalTrackError.size }
        let from = try FileHandle(forReadingFrom: source)
        defer { try? from.close() }
        var to: FileHandle?
        if let destination {
            try Data().write(to: destination, options: [.withoutOverwriting, .completeFileProtection])
            to = try FileHandle(forWritingTo: destination)
        }
        defer { try? to?.close() }
        var count = 0
        var bytes = Data()
        var digest = SHA256()
        while true {
            try Task.checkCancellation()
            guard let next = try from.read(upToCount: min(limit - count + 1, 262_144)), !next.isEmpty else { break }
            guard next.count <= limit - count else { throw LocalTrackError.size }
            count += next.count
            if let to {
                if bytes.count < 12 { bytes.append(contentsOf: next.prefix(12 - bytes.count)) }
                digest.update(data: next)
                try to.write(contentsOf: next)
            } else {
                bytes.append(next)
            }
        }
        try to?.synchronize()
        guard count > 0, attrs.fileSize == nil || count == attrs.fileSize else { throw LocalTrackError.invalidFile }
        let fingerprint = destination == nil ? "" : digest.finalize().map { String(format: "%02x", Int($0)) }.joined()
        return (bytes, fingerprint)
    }
}

private actor LocalCopies {
    static let shared = LocalCopies()
    private let root: URL
    private let markFolder: URL
    private var swept = false
    private var indexFile: URL { markFolder.appendingPathComponent("positions.json") }

    init() {
        #if DEBUG && targetEnvironment(simulator)
        let base = SimulatorMediaFiles.root ?? URL.applicationSupportDirectory
        #else
        let base = URL.applicationSupportDirectory
        #endif
        root = base.appendingPathComponent("SpeaklyLocalSession-v1", isDirectory: true)
        markFolder = base.appendingPathComponent("SpeaklyLocalMarks-v1", isDirectory: true)
    }

    func clearMarks() throws {
        try Task.checkCancellation()
        if FileManager.default.fileExists(atPath: indexFile.path) {
            // The confirmation authorizes deletion of one local mark file,
            // never a whole directory, symbolic link or the imported track.
            try LocalMediaCleanup.clearIndex(in: markFolder)
        }
    }

    func marks(_ track: LocalTrack, digest: String, toggling index: Int?) throws -> [Int] {
        try Task.checkCancellation()
        var value = LocalCueMarks()
        if FileManager.default.fileExists(atPath: indexFile.path) {
            let attrs = try indexFile.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard attrs.isRegularFile == true, attrs.isSymbolicLink == false, let bytes = attrs.fileSize,
                  bytes <= LocalCueMarks.limit else { throw LocalTrackError.invalidFile }
            value = try LocalCueMarks(data: Data(contentsOf: indexFile))
        }
        if let index {
            try value.toggle(track, index: index, digest: digest)
            try Task.checkCancellation()
            if value.isEmpty {
                try clearMarks()
            } else {
                var folder = markFolder
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true,
                                                        attributes: [.protectionKey: FileProtectionType.complete])
                var metadata = URLResourceValues()
                metadata.isExcludedFromBackup = true
                try folder.setResourceValues(metadata)
                let data = try value.encoded()
                try Task.checkCancellation()
                try data.write(to: indexFile, options: [.atomic, .completeFileProtection])
            }
        }
        return value.markedIndices(track, digest: digest)
    }

    func remove(_ id: UUID) {
        LocalMediaCleanup.discard(id, in: root)
    }

    func prepare(id: UUID, media: URL, captions: URL, join: Bool) async throws -> (URL, LocalTrack, String) {
        let ext = media.pathExtension.lowercased()
        guard LocalTrack.extensions.contains(ext), ["srt", "vtt"].contains(captions.pathExtension.lowercased()) else {
            throw LocalTrackError.invalidFile
        }
        let files = FileManager.default
        var container = root
        try files.createDirectory(at: container, withIntermediateDirectories: true,
                                  attributes: [.protectionKey: FileProtectionType.complete])
        guard LocalMediaCleanup.isDirectory(container) else { throw LocalTrackError.invalidFile }
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try container.setResourceValues(flags)
        // Only UUID directories from interrupted sessions; never touch the originals or other stores.
        if !swept {
            try LocalMediaCleanup.sweep(container)
            swept = true
        }
        let directory = container.appendingPathComponent(id.uuidString, isDirectory: true)
        try files.createDirectory(at: directory, withIntermediateDirectories: false,
                                  attributes: [.protectionKey: FileProtectionType.complete])
        let file = directory.appendingPathComponent("track." + ext)
        let reader = MediaRead()
        let subtitleReader = MediaRead()
        do {
            return try await withTaskCancellationHandler {
                let text = try subtitleReader.read(from: captions, limit: LocalTrack.subtitleBytes).bytes
                let (header, digest) = try reader.read(from: media, limit: LocalTrack.maximumBytes, into: file)
                guard LocalTrack.matchesHeader(header, fileExtension: ext) else { throw LocalTrackError.codec }
                try Task.checkCancellation()
                let duration = try await inspectedDuration(file)
                try Task.checkCancellation()
                let track = try LocalTrack(id: id, subtitles: text, duration: duration, join: join)
                try Task.checkCancellation()
                return (file, track, digest)
            } onCancel: {
                reader.cancel()
                subtitleReader.cancel()
            }
        } catch {
            remove(id)
            throw error
        }
    }
}

private func restrictedAsset(_ url: URL) -> AVURLAsset {
    AVURLAsset(url: url, options: [
        AVURLAssetReferenceRestrictionsKey: NSNumber(value: AVAssetReferenceRestrictions.forbidAll.rawValue),
        AVURLAssetAllowsCellularAccessKey: false,
        AVURLAssetAllowsExpensiveNetworkAccessKey: false,
        AVURLAssetAllowsConstrainedNetworkAccessKey: false
    ])
}

private func inspectedDuration(_ file: URL) async throws -> Double {
    let asset = restrictedAsset(file)
    let playable = try await asset.load(.isPlayable)
    let protected = try await asset.load(.hasProtectedContent)
    guard playable, !protected else { throw LocalTrackError.codec }
    let duration = try await asset.load(.duration)
    let audio = try await asset.loadTracks(withMediaType: .audio)
    let video = try await asset.loadTracks(withMediaType: .video)
    guard (1...4).contains(audio.count), video.count <= 2 else { throw LocalTrackError.codec }
    for track in audio {
        let descriptions = try await track.load(.formatDescriptions)
        guard !descriptions.isEmpty, descriptions.allSatisfy({
            [kAudioFormatMPEG4AAC, kAudioFormatMPEGLayer3, kAudioFormatAppleLossless, kAudioFormatLinearPCM]
                .contains(CMFormatDescriptionGetMediaSubType($0))
        }) else { throw LocalTrackError.codec }
    }
    for track in video {
        let descriptions = try await track.load(.formatDescriptions)
        guard !descriptions.isEmpty, descriptions.allSatisfy({
            [kCMVideoCodecType_H264, kCMVideoCodecType_HEVC].contains(CMFormatDescriptionGetMediaSubType($0))
        }) else { throw LocalTrackError.codec }
    }
    return duration.seconds
}

/// Only play audio from the inspected private copy, never a URL passed by the UI.
@MainActor
public final class DeviceLocalMediaService: NSObject, LocalMediaService, LocalCueMarker, LocalMediaRestoring {
    private var current: (file: URL, lesson: LocalTrack, digest: String)?
    private var revision: UInt64 = 0
    private var playback: UInt64 = 0
    private var player: AVPlayer?
    private var active = false
    private let session = AVAudioSession.sharedInstance()

    public override init() {
        super.init()
        for name in [AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification,
                     AVAudioSession.mediaServicesWereResetNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(changed(_:)), name: name, object: nil)
        }
    }

    @objc private nonisolated func changed(_ note: Notification) {
        if note.name == AVAudioSession.routeChangeNotification {
            // Only a real device change stops playback; a Bluetooth profile switch or category change does not.
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
                  [.oldDeviceUnavailable, .newDeviceAvailable, .noSuitableRouteForCategory].contains(reason)
            else { return }
        } else if note.name == AVAudioSession.interruptionNotification {
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  raw == AVAudioSession.InterruptionType.began.rawValue else { return }
        }
        Task { @MainActor [weak self] in self?.stop() }
    }

    public func open(media: URL, subtitles: URL, join: Bool) async throws -> LocalTrack {
        let candidate = try await adopt(media: media, subtitles: subtitles, join: join, expected: nil)
        return candidate.0
    }

    public func reopen(media: URL, subtitles: URL, source: MediaShelfSource, line: Int) async throws -> (LocalTrack, Int) {
        try await adopt(media: media, subtitles: subtitles, join: source.join, expected: (source, line))
    }

    private func adopt(media: URL, subtitles: URL, join: Bool,
                       expected: (MediaShelfSource, Int)?) async throws -> (LocalTrack, Int) {
        stop()
        revision &+= 1
        let ticket = revision, id = UUID()
        let (url, proposed, digest) = try await LocalCopies.shared.prepare(
            id: id, media: media, captions: subtitles, join: join
        )
        guard !Task.isCancelled, revision == ticket else {
            await LocalCopies.shared.remove(id)
            throw CancellationError()
        }
        let selected: Int
        if let (source, line) = expected {
            guard let matched = source.restoredLine(line, in: proposed, mediaDigest: digest) else {
                // Remove only the rejected candidate. Keep the former lesson, file, bookmarks and cue available.
                await LocalCopies.shared.remove(id)
                throw LocalTrackError.invalidFile
            }
            selected = matched
        } else { selected = 0 }
        let previous = current?.lesson.id
        stop()
        current = (url, proposed, digest)
        if let previous { Task { await LocalCopies.shared.remove(previous) } }
        return (proposed, selected)
    }

    public func marks(for id: UUID, toggling index: Int?) async throws -> [Int] {
        guard let current, current.lesson.id == id else { throw LocalTrackError.unavailable }
        return try await LocalCopies.shared.marks(current.lesson, digest: current.digest, toggling: index)
    }

    public func clearCueMarks() async throws {
        try await LocalCopies.shared.clearMarks()
    }

    // The screen keeps its lesson across tab switches, so the copy goes when the service does.
    deinit {
        if let old = current?.lesson.id { Task { await LocalCopies.shared.remove(old) } }
    }

    public func stop() {
        playback &+= 1
        player?.pause()
        player?.currentItem?.cancelPendingSeeks()
        player?.replaceCurrentItem(with: nil)
        player = nil
        if active {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            active = false
        }
    }

    public func close() {
        revision &+= 1
        stop()
        if let old = current?.lesson.id { Task { await LocalCopies.shared.remove(old) } }
        current = nil
    }

    private func verify(_ ticket: UInt64, _ item: AVPlayerItem) throws {
        try Task.checkCancellation()
        guard playback == ticket else { throw CancellationError() }
        guard item.status != .failed else { throw LocalTrackError.unavailable }
    }

    public func play(id: UUID, index: Int, offset: Int, rate: Double) async throws {
        try Task.checkCancellation()
        guard let current, id == current.lesson.id, rate.isFinite, (0.5...1.25).contains(rate),
              let span = current.lesson.range(index: index, offsetTenths: offset) else {
            throw LocalTrackError.outOfRange
        }
        stop()
        let ticket = playback
        defer { if ticket == playback { stop() } }
        let item = AVPlayerItem(asset: restrictedAsset(current.file))
        let output = AVPlayer(playerItem: item)
        output.allowsExternalPlayback = false
        output.audiovisualBackgroundPlaybackPolicy = .pauses
        player = output
        for _ in 0..<120 {
            try verify(ticket, item)
            if item.status == .readyToPlay { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        try verify(ticket, item)
        guard item.status == .readyToPlay else { throw LocalTrackError.unavailable }
        let start = CMTime(seconds: span.lowerBound, preferredTimescale: 600)
        let end = CMTime(seconds: span.upperBound, preferredTimescale: 600)
        item.forwardPlaybackEndTime = end
        let sought = await output.seek(to: start, toleranceBefore: .zero, toleranceAfter: .zero)
        try verify(ticket, item)
        guard sought else { throw LocalTrackError.unavailable }
        try session.setCategory(.playback, mode: .default)
        try session.setActive(true)
        active = true
        output.playImmediately(atRate: Float(rate))
        let clock = ContinuousClock()
        let timeout = clock.now.advanced(by: .seconds((span.upperBound - span.lowerBound) / rate + 5))
        while clock.now < timeout {
            try await Task.sleep(for: .milliseconds(50))
            try verify(ticket, item)
            let position = output.currentTime().seconds
            if position >= span.upperBound - 0.01 { return }
        }
        throw LocalTrackError.unavailable
    }
}

/// A read of the selected file only. No credentials, upload, cache or tracking of the file URL.
public actor DeviceCaptionImport {
    public init() {}

    public func paste(_ text: String) throws -> YouTubeCaptions {
        guard text.utf8.count <= YouTubeCaptions.subtitleBytes else { throw LocalTrackError.size }
        return try YouTubeCaptions(data: Data(text.utf8))
    }

    public func restore(_ source: MediaShelfSource, at position: MediaShelfPosition) throws -> YouTubeCaptions.RestoredPassage {
        try YouTubeCaptions.RestoredPassage(source: source, position: position)
    }

    public func open(_ file: URL) async throws -> YouTubeCaptions {
        guard ["srt", "vtt"].contains(file.pathExtension.lowercased()) else { throw LocalTrackError.invalidFile }
        let reader = MediaRead()
        return try await withTaskCancellationHandler {
            let data = try reader.read(from: file, limit: YouTubeCaptions.subtitleBytes).bytes
            try Task.checkCancellation()
            return try YouTubeCaptions(data: data)
        } onCancel: {
            reader.cancel()
        }
    }
}
extension DeviceLocalMediaService: MediaSpeakingSource, MediaFileIdentitySource {
    public var openedMediaDigest: String? { current?.digest }

    public func makeMediaSpeakingAudio() -> any PronunciationAudio {
        DevicePronunciationAudio(root: Bundle.main.bundleURL)
    }
}
#endif
