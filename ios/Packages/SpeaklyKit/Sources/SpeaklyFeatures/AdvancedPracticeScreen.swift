#if os(iOS)
import SpeaklyCore
import SwiftUI

private enum AdvancedMode: String, CaseIterable {
    case micro = "micro-dictation"
    case gist = "gist-detail"
    case contrast = "sound-transfer"
    case echo = "echo-shadow"
    case retell = "retell-432"
    case gap = "information-gap"

    func label(_ english: Bool) -> String {
        switch self {
        case .micro: english ? "Catch missing words" : "Nghe chép chỗ dễ sót"
        case .gist: english ? "Main idea and details" : "Nghe ý chính và chi tiết"
        case .contrast: english ? "Tell sounds apart" : "Nghe phân biệt âm"
        case .echo: english ? "Echo and shadow" : "Nhắc theo cụm và shadowing"
        case .retell: english ? "Retell 4–3–2" : "Kể lại 4–3–2"
        case .gap: english ? "Find missing information" : "Hội thoại tìm thông tin thiếu"
        }
    }

    var symbol: String {
        switch self {
        case .micro: "headphones"
        case .gist: "ear"
        case .contrast: "waveform"
        case .echo: "mic"
        case .retell: "timer"
        case .gap: "bubble.left.and.bubble.right"
        }
    }
}

/// Embed in a NavigationStack. The injected voice belongs to this screen only.
@MainActor
public struct AdvancedPracticeScreen: View {
    private let english: Bool
    private let onBusy: @MainActor (Bool) -> Void
    @State private var player: PronunciationPlayback
    @State private var shadow: (any AdvancedShadow)?

    public init(english: Bool, audio: any PronunciationAudio, shadow: (any AdvancedShadow)? = nil,
                onBusy: @escaping @MainActor (Bool) -> Void = { _ in }) {
        self.english = english
        self.onBusy = onBusy
        _player = State(initialValue: PronunciationPlayback(audio))
        _shadow = State(initialValue: shadow)
    }

    public var body: some View {
        Group {
            if let pack = AdvancedPack.bundled {
                List {
                    Section(english ? "Listening" : "Luyện nghe") {
                        destination(.micro, pack)
                        destination(.gist, pack)
                    }
                    Section(english ? "Pronunciation and rhythm" : "Phát âm và nhịp nói") {
                        destination(.contrast, pack)
                        destination(.echo, pack)
                    }
                    Section(english ? "Speaking" : "Luyện nói") {
                        destination(.retell, pack)
                        destination(.gap, pack)
                    }
                    Section {
                        Text(english
                            ? "These activities use your installed US English voice. No AI or upload. Recordings are temporary and for self-review, not pronunciation scores."
                            : "Mẫu dùng giọng Anh Mỹ đã cài trên máy. Không cần AI hay tải lên. Bản ghi chỉ lưu tạm để tự nghe, không dùng chấm phát âm.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
            } else {
                ContentUnavailableView(english ? "Lessons unavailable" : "Chưa mở được bài", systemImage: "books.vertical")
            }
        }
        .navigationTitle(english ? "Advanced" : "Nâng cao")
    }

    private func destination(_ mode: AdvancedMode, _ pack: AdvancedPack) -> some View {
        NavigationLink {
            AdvancedExercise(mode: mode, pack: pack, english: english, player: player, shadow: shadow, onBusy: onBusy)
        } label: {
            Label(mode.label(english), systemImage: mode.symbol)
        }
        .accessibilityIdentifier("advanced." + mode.rawValue)
    }
}

private struct AdvancedExercise: View {
    let mode: AdvancedMode
    let pack: AdvancedPack
    let english: Bool
    let player: PronunciationPlayback
    let shadow: (any AdvancedShadow)?
    let onBusy: @MainActor (Bool) -> Void
    @State private var index = 0
    @State private var attempt = 0
    @State private var timing = false
    @Environment(\.scenePhase) private var phase

    private var count: Int {
        switch mode {
        case .micro: pack.clips.count
        case .gist: pack.gist.count
        case .contrast: pack.contrasts.count
        case .echo: pack.echo.count
        case .retell: pack.storyPairs.count
        case .gap: pack.gap.count
        }
    }

    private func title(_ slot: Int) -> String {
        let lang = english ? 1 : 0
        switch mode {
        case .micro, .gist: return "\(slot + 1) / \(count)"
        case .contrast: return "/" + pack.contrasts[slot].phones.joined(separator: "/ — /") + "/"
        case .echo: return pack.echo[slot].title[lang]
        case .retell: return pack.storyPairs[slot][0].title[lang]
        case .gap: return pack.gap[slot].title[lang]
        }
    }

    private func move(_ next: Int) {
        guard !timing, !player.busy, (0..<count).contains(next) else { return }
        shadow?.stop()
        player.cancel(clear: true)
        index = next
        attempt += 1
    }

    var body: some View {
        Form {
            Section {
                Picker(english ? "Exercise" : "Bài luyện", selection: Binding(get: { index }, set: { move($0) })) {
                    ForEach(0..<count, id: \.self) { slot in Text(title(slot)).tag(slot) }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("advanced.choose")
                .disabled(timing || player.busy)
            }
            Group {
                switch mode {
                case .micro:
                    AdvancedMicroView(clip: pack.clips[index], english: english, player: player)
                case .gist:
                    AdvancedGistView(story: pack.gist[index], english: english, player: player)
                case .contrast:
                    AdvancedContrastView(pair: pack.contrasts[index], english: english, player: player)
                case .echo:
                    AdvancedEchoView(unit: pack.echo[index], english: english, player: player, shadow: shadow)
                case .retell:
                    AdvancedRetellView(stories: pack.storyPairs[index], english: english, player: player, timing: $timing)
                case .gap:
                    AdvancedGapView(scene: pack.gap[index], english: english, player: player)
                }
            }
            .id(attempt)
            Section {
                Button(english ? "Try this one again" : "Làm lại bài này", systemImage: "arrow.counterclockwise") {
                    move(index)
                }
                .accessibilityIdentifier("advanced.retry")
                Button(english ? "Another exercise" : "Đổi bài", systemImage: "arrow.right") {
                    move((index + 1) % count)
                }
                .accessibilityIdentifier("advanced.next")
            }
            .disabled(timing || player.busy)
        }
        .navigationTitle(mode.label(english))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: timing || player.state != .idle) { _, busy in onBusy(busy) }
        .onChange(of: phase) { _, next in
            if next == .background {
                shadow?.stop()
                timing = false
                player.interrupt()
            }
        }
        .onDisappear {
            shadow?.stop()
            timing = false
            player.cancel(clear: true)
            onBusy(false)
        }
    }
}

/// Standalone local recording when there is no model to compare against.
struct AdvancedCapture: View {
    let english: Bool
    let player: PronunciationPlayback
    let seconds: Int
    var shadow: (any AdvancedShadow)?
    var track: String?
    @State private var requestedShadow = false
    @State private var missingVoice = false

    var body: some View {
        if player.busy {
            if player.state == .recording {
                Button(english ? "Stop recording" : "Dừng ghi", systemImage: "stop.circle.fill") { player.finish() }
                    .tint(.red)
            } else {
                ProgressView(english ? "Preparing recording" : "Đang chuẩn bị bản ghi")
            }
            Button(english ? "Cancel" : "Hủy") { player.cancel() }
        } else {
            if track != nil, shadow != nil {
                Button(english ? "Record while shadowing" : "Ghi âm và shadowing", systemImage: "headphones") {
                    missingVoice = false
                    requestedShadow = true
                    player.record(seconds: seconds)
                }
                .accessibilityIdentifier("advanced.shadow.record")
            }
            Button(english ? "Record my voice" : "Ghi âm giọng tôi", systemImage: "mic.fill") {
                requestedShadow = false
                player.record(seconds: seconds)
            }
            .accessibilityIdentifier("advanced.record")
            if player.hasTake {
                Button(english ? "Play my recording" : "Nghe lại bản ghi", systemImage: "waveform") {
                    player.replay()
                }
                if let track {
                    Button(english ? "Model then me" : "Nghe mẫu rồi nghe lại") {
                        player.play(.init(text: track), thenTake: true)
                    }
                }
            }
        }
        VoiceNotice(english: english, player: player)
        if missingVoice {
            Text(english ? "US voice unavailable. Record your voice separately." : "Chưa có giọng Anh Mỹ. Hãy ghi riêng giọng của bạn.")
        }
        Text(english
            ? "Up to \(seconds) s. Only the latest take is kept, until you change steps or leave."
            : "Tối đa \(seconds) giây. Chỉ giữ bản ghi gần nhất đến khi đổi bước hoặc rời bài.")
            .font(.footnote).foregroundStyle(.secondary)
            .onChange(of: player.state) { _, next in
                if next == .recording, requestedShadow, let track {
                    requestedShadow = false
                    if shadow?.start(track) != true {
                        missingVoice = true
                        player.cancel()
                    }
                } else if next != .requesting {
                    shadow?.stop()
                    requestedShadow = false
                }
            }
            .onDisappear { shadow?.stop() }
    }
}
#endif
