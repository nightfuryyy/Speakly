#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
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
        case .echo: english ? "Echo and shadow" : "Nhắc theo cụm và Shadowing"
        case .retell: english ? "Retell 4–3–2" : "Kể lại 4–3–2"
        case .gap: english ? "Find missing information" : "Hội thoại tìm thông tin thiếu"
        }
    }

    func detail(_ english: Bool) -> String {
        switch self {
        case .micro: english ? "Listen to a short sentence, find the words you missed and try again."
                             : "Nghe một câu ngắn, tìm đúng chỗ nghe sót và thử lại."
        case .gist: english ? "Listen for the main idea, then pick out the important details."
                            : "Nghe ý chính trước, rồi tìm chi tiết quan trọng."
        case .contrast: english ? "Choose the word you hear, then try a new pair and say it yourself."
                                : "Chọn từ nghe được, thử với cặp từ mới rồi tự nói và đối chiếu."
        case .echo: english ? "Repeat each phrase, then follow the rhythm of the full sentence."
                            : "Nhắc lại từng cụm trước, rồi tập bám theo nhịp câu."
        case .retell: english ? "Tell the same story several times, then try a new topic."
                              : "Kể cùng một chuyện nhiều lượt, rồi thử với chủ đề mới."
        case .gap: english ? "Ask for the missing information, make a suggestion and confirm your plan."
                           : "Hỏi để tìm thông tin còn thiếu, đề xuất và xác nhận thỏa thuận."
        }
    }

    var symbol: String {
        switch self {
        case .micro: "headphones"
        case .gist: "ear"
        case .contrast: "waveform"
        case .echo: "mic"
        case .retell: "timer"
        case .gap: "bubble.left"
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
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var cardTitle: CGFloat = 16
    @ScaledMetric(relativeTo: .subheadline) private var cardDescription: CGFloat = 14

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
                GeometryReader { bounds in
                    let columns = bounds.size.width > 780 && !typeSize.isAccessibilitySize ? 3 : 1
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            SpeaklyDisplay(english ? "Advanced practice" : "Bài luyện nâng cao", style: .title)
                                .accessibilityIdentifier("advanced.home.title")
                            Divider()
                            Text(english
                                 ? "Choose the skill you want to work on. No API key is needed, and recordings stay on this device."
                                 : "Chọn theo điểm bạn hay vướng. Các bài này không cần API key; bản ghi, nếu có, chỉ ở trên thiết bị.")
                                .font(.body).lineSpacing(3).foregroundStyle(SpeaklyWeb.muted)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("advanced.home.intro")
                            group(english ? "Listening" : "Luyện nghe", [.micro, .gist, .contrast], pack, columns, "listening")
                            group(english ? "Speaking" : "Luyện nói", [.echo, .retell, .gap], pack, columns, "speaking")
                            Text(english
                                 ? "Models use the installed US English voice. Recordings are temporary and for self-review, not pronunciation scores."
                                 : "Mẫu dùng giọng Anh Mỹ đã cài trên máy. Bản ghi chỉ lưu tạm để tự nghe, không dùng chấm phát âm.")
                                .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                        }
                        .padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 14)
                        .frame(maxWidth: 1060).frame(maxWidth: .infinity)
                    }
                }
            } else {
                ContentUnavailableView(english ? "Lessons unavailable" : "Chưa mở được bài", systemImage: "books.vertical")
            }
        }
        .speaklyPage()
        .navigationTitle(english ? "Advanced" : "Nâng cao")
        .toolbar(.hidden, for: .navigationBar)
    }

    private func group(_ title: String, _ modes: [AdvancedMode], _ pack: AdvancedPack, _ count: Int,
                       _ id: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SpeaklyDisplay(title, style: .title3)
                .accessibilityIdentifier("advanced.group." + id)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 11, alignment: .topLeading), count: count),
                      alignment: .leading, spacing: 11) {
                ForEach(modes, id: \.rawValue) { mode in destination(mode, pack, grid: count > 1) }
            }
        }
        .padding(.vertical, 4)
    }

    private func destination(_ mode: AdvancedMode, _ pack: AdvancedPack, grid: Bool) -> some View {
        NavigationLink {
            AdvancedExercise(mode: mode, pack: pack, english: english, player: player, shadow: shadow, onBusy: onBusy)
                .toolbar(.visible, for: .navigationBar)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: mode.symbol).font(.title3)
                    .foregroundStyle(SpeaklyWeb.accentDark).accessibilityHidden(true)
                    .frame(width: 40, height: 40)
                    .background(SpeaklyWeb.accentSoft, in: RoundedRectangle(cornerRadius: 4))
                VStack(alignment: .leading, spacing: 5) {
                    Text(mode.label(english)).font(.system(size: cardTitle, weight: .bold))
                        .foregroundStyle(SpeaklyWeb.ink)
                    Text(mode.detail(english)).font(.system(size: cardDescription)).lineSpacing(2)
                        .foregroundStyle(SpeaklyWeb.muted)
                }
                .fixedSize(horizontal: false, vertical: true)
            }.multilineTextAlignment(.leading).padding(15)
                .frame(maxWidth: .infinity, minHeight: grid ? 108 : 75, alignment: .topLeading)
                .speaklyPanel().contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(mode.label(english)).accessibilityHint(mode.detail(english))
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
