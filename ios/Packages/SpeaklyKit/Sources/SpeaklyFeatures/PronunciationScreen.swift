#if os(iOS)
import Observation
import SpeaklyCore
import SwiftUI

@MainActor
@Observable
final class PronunciationPlayback {
    enum State: Equatable { case idle, playback, requesting, recording, saving }
    private let audio: any PronunciationAudio
    private(set) var state: State = .idle
    private(set) var hasTake = false
    private(set) var error: PracticeError?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var generation = 0

    var busy: Bool { state == .requesting || state == .recording || state == .saving }

    init(_ audio: any PronunciationAudio) {
        self.audio = audio
    }

    func interrupt() {
        guard state != .idle else { return }
        cancel()
        error = .interrupted
    }

    func cancel(clear: Bool = false) {
        generation &+= 1
        work?.cancel()
        work = nil
        audio.stop()
        if clear { audio.recorder.clear() } else { audio.recorder.cancel() }
        hasTake = audio.recorder.hasTake
        state = .idle
        error = nil
    }

    private func start(_ mode: State, _ operation: @escaping @MainActor () async throws -> Void) {
        cancel()
        let key = generation
        audio.recorder.onInterruption = { [weak self] in self?.interrupt() }
        state = mode
        work = Task { @MainActor [weak self] in
            guard let self, !Task.isCancelled, key == generation else { return }
            do { try await operation() }
            catch is CancellationError {}
            catch {
                if generation == key { self.error = (error as? PracticeError) ?? .unavailable }
            }
            if generation == key {
                state = .idle
                hasTake = audio.recorder.hasTake
                work = nil
            }
        }
    }

    func play(_ sample: PronunciationSample, slow: Bool = false, thenTake: Bool = false,
              complete: (@MainActor () -> Void)? = nil) {
        guard !busy else { return }
        start(.playback) { [audio] in
            try await audio.play(sample, slow: slow)
            try Task.checkCancellation()
            if thenTake { try await audio.recorder.replay() }
            try Task.checkCancellation()
            complete?()
        }
    }

    func replay() {
        guard !busy, hasTake else { return }
        start(.playback) { [audio] in try await audio.recorder.replay() }
    }

    func record(seconds: Int) {
        guard !busy else { return }
        start(.requesting) { [weak self] in
            guard let self else { return }
            try await audio.recorder.begin()
            try Task.checkCancellation()
            state = .recording
            try await Task.sleep(for: .seconds(seconds))
            try Task.checkCancellation()
            state = .saving
            try await audio.recorder.finish()
        }
    }

    func finish() {
        guard state == .recording else { return }
        generation &+= 1
        let key = generation
        work?.cancel()
        state = .saving
        work = Task { @MainActor [weak self] in
            guard let self, !Task.isCancelled, key == generation else { return }
            do { try await audio.recorder.finish() }
            catch {
                if key == generation { self.error = (error as? PracticeError) ?? .unavailable }
            }
            if key == generation {
                hasTake = audio.recorder.hasTake
                state = .idle
                work = nil
            }
        }
    }
}

/// The Library opens its full index. Today can instead open the exact matching web shortcut.
public enum PronunciationEntry: Sendable { case ipa, words, rhythm }

/// Present inside a NavigationStack. This screen owns one practice session, not a global audio player.
public struct PronunciationScreen: View {
    private let english: Bool
    private let library: any PronunciationLibrary
    @State private var player: PronunciationPlayback
    @State private var catalog: PronunciationCatalog?
    @State private var failed = false
    @State private var attempt = 0
    @Environment(\.scenePhase) private var phase

    private let initialSection: PronunciationEntry?
    public init(english: Bool, library: any PronunciationLibrary, audio: any PronunciationAudio,
                initialSection: PronunciationEntry? = nil) {
        self.initialSection = initialSection
        self.english = english
        self.library = library
        _player = State(initialValue: PronunciationPlayback(audio))
    }

    public var body: some View {
        Group {
            if let catalog {
                switch initialSection {
                case .ipa: ContrastPracticeView(data: catalog, english: english, player: player)
                case .words: TrapPracticeView(data: catalog, english: english, player: player)
                case .rhythm, nil: index(catalog)
                }
            } else if failed {
                ContentUnavailableView {
                    Label(english ? "Lessons unavailable" : "Chưa mở được bài", systemImage: "books.vertical")
                } description: {
                    Text(english ? "Check the installed lesson pack." : "Kiểm tra gói bài đã cài.")
                } actions: {
                    Button(english ? "Try again" : "Thử lại") { failed = false; attempt += 1 }
                }
            } else {
                ProgressView(english ? "Loading lessons" : "Đang mở bài")
            }
        }
        .navigationTitle(sectionTitle)
        .task(id: attempt) {
            guard catalog == nil else { return }
            do { catalog = try await library.catalog() }
            catch { if !Task.isCancelled { failed = true } }
        }
        .onChange(of: phase) { _, next in if next == .background { player.interrupt() } }
    }

    private var sectionTitle: String {
        switch initialSection {
        case .ipa: english ? "IPA • Sound pairs" : "Luyện IPA"
        case .words: english ? "Tricky words" : "Từ dễ nhầm"
        case .rhythm: english ? "Rhythm and sounds" : "Nhịp và âm"
        case nil: english ? "Pronunciation" : "Phát âm"
        }
    }

    private func index(_ catalog: PronunciationCatalog) -> some View {
        List {
            if initialSection == nil {
                Section {
                    NavigationLink {
                        ContrastPracticeView(data: catalog, english: english, player: player)
                    } label: {
                        Label(english ? "IPA • Sound pairs" : "Luyện IPA", systemImage: "ear")
                            .badge(catalog.pairs.count)
                    }
                    .accessibilityIdentifier("pronunciation.ipa")
                    NavigationLink {
                        TrapPracticeView(data: catalog, english: english, player: player)
                    } label: {
                        Label(english ? "Tricky words" : "Từ dễ nhầm", systemImage: "text.word.spacing")
                            .badge(catalog.words.count)
                    }
                    .accessibilityIdentifier("pronunciation.words")
                }
            }
            Section(english ? "Rhythm and sounds" : "Nhịp và âm") {
                ForEach(DrillMode.allCases, id: \.self) { mode in
                    NavigationLink {
                        SoundPracticeView(data: catalog, english: english, player: player, mode: mode)
                    } label: {
                        Label(mode.title(english), systemImage: mode.icon)
                            .badge(catalog.drills.filter { $0.mode == mode.rawValue }.count)
                    }
                    .accessibilityIdentifier("pronunciation." + mode.rawValue)
                }
            }
            Section {
                Text(english
                    ? "Only listening and multiple-choice answers are checked. You can compare your own recording; this is not a pronunciation score."
                    : "Chỉ chấm lựa chọn và câu nghe phân biệt. Bạn tự so sánh bản thu, không chấm điểm phát âm.")
                Text(english
                    ? "Examples use a bundled clip when available or the US English voice installed on this device."
                    : "Dùng bản thu đi kèm nếu có, hoặc giọng Anh Mỹ đã cài trên máy.")
                Text(catalog.notice).font(.footnote)
            }
            .foregroundStyle(.secondary)
        }
    }
}

struct PracticeLifecycle: ViewModifier {
    let player: PronunciationPlayback
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .onDisappear { player.cancel(clear: true) }
            .onChange(of: phase) { _, state in
                if state == .background { player.interrupt() }
            }
    }
}

struct VoiceNotice: View {
    let english: Bool
    let player: PronunciationPlayback

    var body: some View {
        if let error = player.error {
            Text(message(error))
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("pronunciation.error")
        }
        if player.state == .playback {
            Button(english ? "Stop" : "Dừng", systemImage: "stop.fill") { player.cancel() }
        }
    }

    private func message(_ error: PracticeError) -> String {
        switch error {
        case .microphoneDenied:
            english ? "Enable the microphone in Settings to record." : "Bật micrô trong Cài đặt nếu muốn ghi âm."
        case .interrupted:
            english ? "Audio interrupted. Tap to try again." : "Âm thanh bị ngắt. Bấm để thử lại."
        case .silent:
            english ? "No speech detected. Try closer to the microphone." : "Chưa nghe rõ. Thử nói gần micrô hơn."
        default:
            english ? "Audio unavailable. Check the installed US voice or continue with text."
                : "Chưa phát được. Kiểm tra giọng Anh Mỹ trên máy hoặc tiếp tục bằng chữ."
        }
    }
}

struct SelfComparison: View {
    let english: Bool
    let player: PronunciationPlayback
    let sample: PronunciationSample
    let seconds: Int

    var body: some View {
        switch player.state {
        case .requesting, .recording, .saving:
            if player.state == .requesting {
                Text(english ? "Waiting for microphone permission…" : "Đang chờ quyền micrô…")
            } else if player.state == .recording {
                Button(english ? "Stop recording" : "Dừng ghi", systemImage: "stop.circle.fill") { player.finish() }
                    .tint(.red)
                    .accessibilityIdentifier("pronunciation.finish")
            } else {
                ProgressView(english ? "Preparing playback" : "Đang xử lý bản ghi")
            }
            Button(english ? "Cancel" : "Hủy") { player.cancel() }
        default:
            Button(english ? "Play sample" : "Nghe mẫu", systemImage: "speaker.wave.2.fill") { player.play(sample) }
                .accessibilityIdentifier("pronunciation.sample")
            Button(english ? "Play slowly" : "Nghe chậm", systemImage: "tortoise") { player.play(sample, slow: true) }
                .accessibilityIdentifier("pronunciation.slow")
            Button(english ? (player.hasTake ? "Record again" : "Record") : (player.hasTake ? "Ghi lại" : "Ghi âm"),
                   systemImage: "mic.fill") { player.record(seconds: seconds) }
                .accessibilityIdentifier("pronunciation.record")
            if player.hasTake {
                Button(english ? "My recording" : "Bản thu của tôi", systemImage: "waveform") { player.replay() }
                    .accessibilityIdentifier("pronunciation.replay")
                Button(english ? "Sample then me" : "Mẫu rồi bản thu") { player.play(sample, slow: true, thenTake: true) }
            }
        }
        VoiceNotice(english: english, player: player)
        Text(english
            ? "Up to \(seconds) s. Compare for yourself. Your take stays here until you change targets or leave."
            : "Tối đa \(seconds) giây. Tự so sánh, không chấm điểm. Bản thu chỉ ở máy này, xóa khi đổi nội dung hoặc đóng.")
            .font(.footnote).foregroundStyle(.secondary)
    }
}
#endif
