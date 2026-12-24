#if os(iOS)
import Observation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

@MainActor
@Observable
final class PronunciationPlayback {
    enum State: Equatable { case idle, playback, requesting, recording, saving }
    enum Location: Equatable { case standard, example, quiz, comparison, coaching }
    private let audio: any PronunciationAudio
    private(set) var state: State = .idle
    private(set) var hasTake = false
    private(set) var error: PracticeError?
    private(set) var location: Location = .standard
    private(set) var errorStamp = 0
    private(set) var missingShadowVoice = false
    @ObservationIgnored private var activeShadow: (any AdvancedShadow)?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var generation = 0

    var busy: Bool { state == .requesting || state == .recording || state == .saving }

    @ObservationIgnored private var onFirstTake: (@MainActor () -> Void)?

    init(_ audio: any PronunciationAudio, onFirstTake: (@MainActor () -> Void)? = nil) {
        self.audio = audio
        self.onFirstTake = onFirstTake
    }

    private func saveTake() async throws {
        let key = generation
        try await audio.recorder.finish()
        try Task.checkCancellation()
        guard key == generation, audio.recorder.hasTake else { return }
        let completed = onFirstTake
        onFirstTake = nil
        completed?()
    }

    func interrupt() {
        guard state != .idle else { return }
        let lastLocation = location
        cancel()
        location = lastLocation
        fail(.interrupted)
    }

    /// A call or an unplugged headset closed the microphone. Keep what was already said.
    private func recorderInterrupted() {
        // One unplugged headset can be reported twice. The take is already being kept.
        if state == .saving { return }
        guard state == .recording else { return interrupt() }
        finish()
        fail(.interrupted)
    }

    /// Leaving the screen or the app. Keep what was already said instead of dropping the take.
    func suspend() {
        switch state {
        case .recording: finish()
        case .playback, .requesting: cancel()
        case .saving, .idle: break  // A take that is being finished is about to be kept.
        }
    }

    func source(for sample: PronunciationSample) -> PronunciationSampleSource { audio.source(for: sample) }

    private func fail(_ issue: PracticeError) {
        error = issue
        errorStamp &+= 1
    }

    private func stopShadow() {
        activeShadow?.stop()
        activeShadow = nil
    }

    func cancel(clear: Bool = false) {
        stopShadow()
        missingShadowVoice = false
        generation &+= 1
        work?.cancel()
        work = nil
        audio.stop()
        if clear { audio.recorder.clear() } else { audio.recorder.cancel() }
        hasTake = audio.recorder.hasTake
        state = .idle
        error = nil
        location = .standard
    }

    private func start(_ mode: State, at location: Location, _ operation: @escaping @MainActor () async throws -> Void) {
        cancel()
        self.location = location
        let key = generation
        audio.recorder.onInterruption = { [weak self] in self?.recorderInterrupted() }
        state = mode
        work = Task { @MainActor [weak self] in
            guard let self, !Task.isCancelled, key == generation else { return }
            do { try await operation() }
            catch is CancellationError {}
            catch {
                if generation == key { self.fail((error as? PracticeError) ?? .unavailable) }
            }
            if generation == key {
                state = .idle
                hasTake = audio.recorder.hasTake
                work = nil
            }
        }
    }

    func play(_ sample: PronunciationSample, slow: Bool = false, pace: SamplePace? = nil, thenTake: Bool = false,
              at location: Location = .standard, complete: (@MainActor () -> Void)? = nil) {
        guard !busy else { return }
        start(.playback, at: location) { [audio] in
            if let pace { try await audio.play(sample, pace: pace) }
            else { try await audio.play(sample, slow: slow) }
            try Task.checkCancellation()
            if thenTake { try await audio.recorder.replay() }
            try Task.checkCancellation()
            complete?()
        }
    }

    func replay(at location: Location = .standard) {
        guard !busy, hasTake else { return }
        start(.playback, at: location) { [audio] in try await audio.recorder.replay() }
    }

    func record(seconds: Int, at location: Location = .standard, window: RecordingWindow = .sentence,
                shadow: (voice: any AdvancedShadow, track: String)? = nil,
                didBegin: (@MainActor () -> Void)? = nil) {
        guard !busy, seconds > 0, seconds <= window.rawValue else { return }
        start(.requesting, at: location) { [weak self] in
            guard let self else { return }
            if let shadow {
                await shadow.voice.prepare(shadow.track)
                try Task.checkCancellation()
            }
            try await audio.recorder.begin(window: window)
            try Task.checkCancellation()
            if let shadow {
                guard shadow.voice.start(shadow.track) else {
                    audio.recorder.cancel()
                    missingShadowVoice = true
                    return
                }
                activeShadow = shadow.voice
            }
            state = .recording
            didBegin?()
            try await Task.sleep(for: .seconds(seconds))
            try Task.checkCancellation()
            stopShadow()
            state = .saving
            try await saveTake()
        }
    }

    func finish() {
        guard state == .recording else { return }
        stopShadow()
        generation &+= 1
        let key = generation
        work?.cancel()
        state = .saving
        work = Task { @MainActor [weak self] in
            guard let self, !Task.isCancelled, key == generation else { return }
            do { try await saveTake() }
            catch {
                if key == generation { self.fail((error as? PracticeError) ?? .unavailable) }
            }
            if key == generation {
                hasTake = audio.recorder.hasTake
                state = .idle
                work = nil
            }
        }
        // The screen may already be going away. Stay alive until the microphone is released.
        let finishing = work
        Task { @MainActor in
            await finishing?.value
            withExtendedLifetime(self) {}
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
    /// Server guidance the learner downloaded in Library; nil or bundled source keeps the bundle.
    private let publicSource: PublicSourceSelection?

    public init(english: Bool, library: any PronunciationLibrary, audio: any PronunciationAudio,
                initialSection: PronunciationEntry? = nil, publicSource: PublicSourceSelection? = nil) {
        self.initialSection = initialSection
        self.publicSource = publicSource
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
        .navigationBarTitleDisplayMode(.inline)
        .speaklyPage()
        .task(id: attempt) {
            guard catalog == nil else { return }
            do {
                let bundled = try await library.catalog()
                catalog = bundled.preferringPublic(publicSource?.downloads ?? [])
            }
            catch { if !Task.isCancelled { failed = true } }
        }
        .onChange(of: phase) { _, next in if next == .background { player.suspend() } }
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
        PronunciationPage {
            if initialSection == nil {
                SpeaklyEyebrow(english ? "Offline practice" : "Luyện ngoại tuyến")
                SpeaklyDisplay(english ? "Pronunciation" : "Phát âm", style: .title)
                Text(english ? "Choose a skill, listen to an example, then try it yourself."
                             : "Chọn kỹ năng, nghe mẫu rồi tự luyện theo.")
                    .foregroundStyle(SpeaklyWeb.muted)
                NavigationLink {
                    ContrastPracticeView(data: catalog, english: english, player: player)
                } label: {
                    route(english ? "IPA · Sound pairs" : "Luyện IPA",
                          detail: english ? "\(catalog.pairs.count) sound pairs · Listen and repeat"
                                          : "\(catalog.pairs.count) cặp âm · Nghe và nói theo",
                          icon: "ear")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("pronunciation.ipa")
                NavigationLink {
                    TrapPracticeView(data: catalog, english: english, player: player)
                } label: {
                    route(english ? "Tricky words" : "Từ dễ nhầm",
                          detail: english ? "\(catalog.words.count) words · IPA, examples and common mistakes"
                                          : "\(catalog.words.count) từ · IPA, mẫu nghe và lỗi dễ mắc",
                          icon: "text.word.spacing")
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("pronunciation.words")
            }
            SpeaklyDisplay(english ? "Rhythm and sounds" : "Nhịp và âm", style: .title3)
            ForEach(DrillMode.allCases, id: \.self) { mode in
                let count = catalog.drills.filter { $0.mode == mode.rawValue }.count
                NavigationLink {
                    SoundPracticeView(data: catalog, english: english, player: player, mode: mode)
                } label: {
                    route(mode.title(english), detail: english ? "\(count) exercises" : "\(count) bài luyện", icon: mode.icon)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("pronunciation." + mode.rawValue)
            }
            PronunciationCard(english ? "How feedback works" : "Kết quả có ý nghĩa gì?") {
                Text(english
                     ? "The app checks the listening and multiple-choice answers. Compare recordings yourself; this does not grade your voice."
                     : "Ứng dụng chấm bài nghe phân biệt và câu hỏi lựa chọn. Bản thu để tự so sánh, không chấm điểm giọng nói.")
                Text(english
                     ? "Each example shows its audio source. Device examples require an installed US English voice."
                     : "Nguồn giọng được ghi cạnh mẫu nghe. Mẫu giọng máy cần giọng Anh–Mỹ đã cài.")
                    .foregroundStyle(SpeaklyWeb.muted)
                Text(catalog.notice).font(.footnote).foregroundStyle(SpeaklyWeb.muted)
            }
        }
    }

    private func route(_ title: String, detail: String, icon: String) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: icon)
                .foregroundStyle(SpeaklyWeb.accentDark)
                .frame(width: 38, height: 38)
                .background(SpeaklyWeb.accentSoft, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text(verbatim: title).font(.headline).foregroundStyle(SpeaklyWeb.ink)
                Text(verbatim: detail).font(.subheadline).foregroundStyle(SpeaklyWeb.muted)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(SpeaklyWeb.muted).accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .speaklyPanel()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Exercises share one player. Each clears it when first opened, not when it disappears:
/// switching tabs also makes a screen disappear, and must not cost the learner a take.
struct PracticeLifecycle: ViewModifier {
    let player: PronunciationPlayback
    @State private var opened = false
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .onAppear {
                guard !opened else { return }
                opened = true
                player.cancel(clear: true)
            }
            .onDisappear { player.suspend() }
            .onChange(of: phase) { _, state in
                if state == .background { player.suspend() }
            }
    }
}

/// Also used by the existing Advanced exercises, which preserve their original
/// layout and playback rate. New pages use the action-scoped PronunciationStatus.
struct VoiceNotice: View {
    let english: Bool
    let player: PronunciationPlayback

    var body: some View {
        if let error = player.error {
            Text(Self.message(error, english: english))
                .foregroundStyle(SpeaklyWeb.danger)
                .accessibilityIdentifier("pronunciation.error")
            if error == .microphoneDenied {
                OpenAppSettingsButton(english: english, identifier: "pronunciation.error.settings")
            }
        }
        if player.state == .playback {
            Button(english ? "Stop" : "Dừng", systemImage: "stop.fill") { player.cancel() }
        }
    }

    static func message(_ error: PracticeError, english: Bool) -> String {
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
    @Environment(ReviewModel.self) private var review: ReviewModel?

    private var pace: SamplePace { review?.page?.pace ?? .normal }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            PronunciationSourceNote(source: player.source(for: sample), english: english)
            // Every state keeps the same rows. The button that starts a recording is the one that
            // stops it, so a second tap in the same place can never discard the take.
            PronunciationPairLayout {
                Button(english ? "Play sample" : "Nghe mẫu", systemImage: "speaker.wave.2.fill") {
                    player.play(sample, pace: pace, at: .comparison)
                }
                .buttonStyle(PronunciationActionStyle())
                .accessibilityIdentifier("pronunciation.sample")
                if pace != .half {
                    let slow: SamplePace = pace == .relaxed ? .half : .relaxed
                    Button((english ? "Play slowly · " : "Nghe chậm · ") + slow.label, systemImage: "tortoise") {
                        player.play(sample, pace: slow, at: .comparison)
                    }
                    .buttonStyle(PronunciationActionStyle())
                    .accessibilityIdentifier("pronunciation.slow")
                }
            }
            .disabled(player.busy)
            recordButton
            if player.busy {
                Button(english ? "Cancel recording" : "Hủy bản ghi", systemImage: "xmark") { player.cancel() }
                    .buttonStyle(PronunciationActionStyle())
                    .accessibilityIdentifier("pronunciation.cancel")
            } else if player.hasTake {
                PronunciationPairLayout {
                    Button(english ? "My recording" : "Bản thu của tôi", systemImage: "waveform") {
                        player.replay(at: .comparison)
                    }
                    .buttonStyle(PronunciationActionStyle(primary: true))
                    .accessibilityIdentifier("pronunciation.replay")
                    Button(english ? "Sample then me" : "Mẫu rồi bản thu", systemImage: "headphones") {
                        player.play(sample, pace: pace, thenTake: true, at: .comparison)
                    }
                    .buttonStyle(PronunciationActionStyle())
                    .accessibilityIdentifier("pronunciation.compare")
                }
            }
            PronunciationStatus(english: english, player: player, location: .comparison)
            Text(english
                 ? "Up to \(seconds) s · compare for yourself."
                 : "Tối đa \(seconds) giây · tự so sánh, không chấm điểm.")
                .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
        }
    }

    @ViewBuilder private var recordButton: some View {
        switch player.state {
        case .requesting:
            waiting(english ? "Preparing microphone…" : "Đang mở micrô…")
        case .recording:
            Button(english ? "Stop recording" : "Dừng ghi", systemImage: "stop.circle.fill") { player.finish() }
                .buttonStyle(PronunciationActionStyle(primary: true))
                .accessibilityIdentifier("pronunciation.finish")
        case .saving:
            waiting(english ? "Preparing playback…" : "Đang xử lý bản ghi…")
        default:
            Button(english ? (player.hasTake ? "Record again" : "Record") : (player.hasTake ? "Ghi lại" : "Ghi âm"),
                   systemImage: "mic.fill") {
                player.record(seconds: seconds, at: .comparison)
            }
            .buttonStyle(PronunciationActionStyle(primary: !player.hasTake))
            .accessibilityIdentifier("pronunciation.record")
        }
    }

    /// Status, not a dimmed button. Same height as the button it replaces, so nothing jumps.
    private func waiting(_ message: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().accessibilityHidden(true)
            Text(message).font(.subheadline.weight(.semibold)).foregroundStyle(SpeaklyWeb.muted)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
#endif
