#if !INSTALL_A
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SpeaklyFeatures
import SpeaklyServices
import SwiftUI

// Reuse version-1 position, including older café saves.
nonisolated struct TodayTopicRepository: LessonRepository {
    let positions: LocalStore
    let library: LearningFileStore

    func load() async throws -> Lesson {
        if let saved = try? await positions.restore(), saved.version == 1, saved.lessonID != "topic:topic-0",
           let catalog = try? await library.catalog(),
           let lesson = catalog.decks.first(where: { $0.id == saved.lessonID })?.speakingLesson,
           lesson.lines.contains(where: { $0.id == saved.lineID }) {
            return lesson
        }
        return try await positions.load()
    }

    func restore() async throws -> Position? { try await positions.restore() }
    func save(_ position: Position) async throws { try await positions.save(position) }
}

// Keep the original recorder and consent boundary. Only sample playback is routed.
@MainActor
final class TodayPracticeAudio: ReviewTakeSource, LocalTakeFiles {
    private let device: DeviceAudio
    private let library: LearningFileStore
    private let online: (any SampleVoiceClient)?
    private var speaker: LearningAudio?
    var onInterruption: (@MainActor () -> Void)?
    var hasTake: Bool { device.hasTake }
    var reachedLimit: Bool { device.reachedLimit }
    var inputLevel: Float { device.inputLevel }
    var takeDurationSeconds: Double? { device.takeDurationSeconds }

    init(device: DeviceAudio, library: LearningFileStore, online: (any SampleVoiceClient)?) {
        self.device = device
        self.online = online
        self.library = library
        bindDevice()
    }

    private func bindDevice() {
        device.onInterruption = { [weak self] in self?.onInterruption?() }
    }

    func playSample(_ path: String) async throws { try await playSample(path, pace: .normal) }

    func playSample(_ path: String, pace: SamplePace) async throws {
        let catalog = try await library.catalog()
        try Task.checkCancellation()
        guard speaker == nil, LearningCard.webSentenceID(for: path) != nil,
              let deck = catalog.decks.first(where: { path.hasPrefix($0.id + ":") && $0.kind == .topic }),
              let card = deck.cards.first(where: { $0.id == path }) else { throw PracticeError.content }
        let voice = LearningAudio(card: card, device: device, online: online)
        voice.onInterruption = { [weak self] in self?.onInterruption?() }
        speaker = voice
        defer {
            if speaker === voice {
                speaker = nil
                bindDevice()
            }
        }
        try await voice.playSample(path, pace: pace)
    }

    func begin() async throws { try await device.begin() }
    func begin(window: RecordingWindow) async throws { try await device.begin(window: window) }
    func finish() async throws { try await device.finish() }
    func replay() async throws { try await device.replay() }
    func localTranscript() async throws -> String { try await device.localTranscript() }
    func localTranscript(requestPermission: Bool) async throws -> String {
        try await device.localTranscript(requestPermission: requestPermission)
    }
    func importTake(from url: URL, window: RecordingWindow) async throws {
        try await device.importTake(from: url, window: window)
    }
    func exportLocalTake() throws -> Data { try device.exportLocalTake() }
    func takeForApprovedReview() throws -> Data { try device.takeForApprovedReview() }

    func cancel() {
        if let speaker {
            self.speaker = nil
            speaker.cancel()
            bindDevice()
        } else { device.cancel() }
    }

    func clear() {
        cancel()
        device.clear()
    }
}

/// Single-word speech uses the existing Apple-only LearningAudio voice selector,
/// never an optional extension/personal voice, provider, microphone or learner take.
@MainActor
final class TodayDeviceWordAudio: PracticeWordAudio {
    let recorder: any PracticeAudio
    private var active: LearningAudio?
    private var interruption: (@MainActor () -> Void)?

    init(device: DeviceAudio) { recorder = device }

    func play(word text: String, pace: SamplePace) async throws {
        guard active == nil, text.utf8.count <= 80,
              let word = LearningDraft.reading(text, wholeOnly: true)?.cards.first
        else { throw PracticeError.unavailable }
        try Task.checkCancellation()
        interruption = recorder.onInterruption
        let speaker = LearningAudio(card: word, device: recorder)
        speaker.onInterruption = interruption
        active = speaker
        defer { if active === speaker { release() } }
        try await speaker.playSample(word.id, pace: pace)
    }

    func stop() {
        guard let active else { return }
        release()
        active.cancel()
    }

    private func release() {
        active = nil
        recorder.onInterruption = interruption
        interruption = nil
    }
}

struct TodayTopicPicker: View {
    let shelf: LearningShelf
    let current: String?
    let english: Bool
    let onSelect: (Lesson) -> Void
    @State private var expanded = false

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        Group {
            if let catalog = shelf.catalog {
                let all = catalog.decks.compactMap(\.speakingLesson)
                if all.isEmpty {
                    ContentUnavailableView(t("Không có chủ đề ngoại tuyến", "No offline topics"), systemImage: "books.vertical")
                } else { choices(all) }
            } else if shelf.invalidCatalog {
                ContentUnavailableView {
                    Label(t("Chưa mở được chủ đề", "Topics unavailable"), systemImage: "books.vertical")
                } description: {
                    Text(t("Kiểm tra gói bài có sẵn trên máy.", "Check the lesson pack installed on this device."))
                } actions: {
                    Button(t("Thử lại", "Try again")) { Task { await shelf.load() } }
                }
            } else {
                ProgressView(t("Đang mở chủ đề…", "Opening topics…"))
            }
        }
        .speaklyPage()
        .navigationTitle(t("Chọn chủ đề", "Choose a topic"))
        .navigationBarTitleDisplayMode(.inline)
        .task { if !shelf.didLoadCatalog { await shelf.load() } }
    }

    private func choices(_ all: [Lesson]) -> some View {
        let extra = all.dropFirst(4)
        let fifth = extra.first(where: { $0.id == current }) ?? extra.first
        let quick = Array(all.prefix(4)) + (fifth.map { [$0] } ?? [])
        return SpeaklyList {
            Section(expanded ? t("Tất cả chủ đề", "All topics") : t("Chủ đề hay dùng", "Quick choices")) {
                ForEach(expanded ? all : quick) { lesson in row(lesson) }
                if !expanded && quick.count < all.count {
                    Button(t("Xem tất cả chủ đề", "See all topics")) { expanded = true }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("today.topics.showAll")
                }
            }
        }
    }

    private func row(_ lesson: Lesson) -> some View {
        let selected = lesson.id == current
        return Button { onSelect(lesson) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(english ? lesson.titleEN : lesson.titleVI).foregroundStyle(SpeaklyWeb.ink)
                    Text(lesson.level).font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                }
                Spacer(minLength: 4)
                if selected {
                    Image(systemName: "checkmark").foregroundStyle(SpeaklyWeb.accent)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("today.topic." + lesson.id)
    }
}
#endif
