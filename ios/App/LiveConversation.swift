import AVFoundation
import SpeaklyCore
import SpeaklyFeatures
import SpeaklyServices
import SpeaklyDesign
import SwiftUI

struct ConversationLauncher: View {
    let prompt: String
    let english: Bool
    let ai: any AIClient
    let player: PracticeModel
    /// Other screens cache which AI service is ready; tell them once this sheet has closed.
    let settingsChanged: () -> Void
    @State private var open = false
    @State private var visitedSettings = false
    var body: some View {
        Button { open = true } label: {
            Label(english ? "Live conversation" : "Hội thoại Live", systemImage: "waveform.circle")
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("conversation.live")
        .sheet(isPresented: $open, onDismiss: {
            if visitedSettings { visitedSettings = false; settingsChanged() }
        }) {
            LiveConversation(prompt: prompt, english: english, ai: ai, player: player,
                             visitedSettings: $visitedSettings)
        }
    }
}

@Observable @MainActor
private final class LiveTurn {
    enum Phase { case idle, permission, connecting, listening, finishing, responding }
    var phase = Phase.idle
    var transcript = ""
    var interim = ""
    var reply = ""
    var error = ""
    var microphoneDenied = false
    /// The turn lasts at most 45 seconds; nil before the microphone is open.
    var listeningSince: Date?
    var question = ""
    private var version = UUID()
    private var input: LiveInput?
    private var mic = LiveMicrophone()
    private var job: Task<Void, Never>?
    private var producer: Task<Void, Never>?
    private let speech = AVSpeechSynthesizer()
    /// Alive while a reply is read aloud and this screen holds the speaker.
    private var reading: Task<Void, Never>?

    private func permits(_ id: UUID) -> Bool {
        id == version && UIApplication.shared.applicationState == .active && phase != .idle
    }

    /// Live must send words only to Google, so every other text route has to be off.
    static func canReply(_ state: AIState) -> Bool {
        state.ready && state.primary == .gemini && !state.useManagedText && !state.textFallback
    }

    func begin(_ client: any AIClient, english: Bool, player: PracticeModel) {
        guard phase == .idle else { return }
        speech.stopSpeaking(at: .immediate)
        releaseSpeaker()
        let id = UUID()
        version = id
        let capture = LiveMicrophone()
        mic = capture
        phase = .permission
        error = ""
        microphoneDenied = false
        job = Task { [self] in
            do {
                let config = await client.snapshot()
                guard Self.canReply(config) else {
                    if version == id {
                        error = english
                            ? "Select personal Gemini and turn off text fallback before starting Live."
                            : "Chọn Gemini cá nhân và tắt dự phòng văn bản trước khi bật Live."
                        cancel()
                    }
                    return
                }
                guard let service = client as? any LiveTranscriptionClient,
                      let stream = LiveInput(state: config, confirmedLiveSending: true, exercise: .sentence)
                else { throw AIFailure(.settings) }
                try Task.checkCancellation()
                try await capture.prepare()
                // The first microphone prompt leaves the app briefly inactive, and the
                // permission reply can arrive before it is active again. Wait for that
                // instead of treating it as a cancellation; leaving the app cancels via scenePhase.
                for _ in 0..<30 where version == id && UIApplication.shared.applicationState != .active {
                    try await Task.sleep(for: .milliseconds(100))
                }
                guard permits(id) else { throw CancellationError() }
                phase = .connecting
                input = stream
                let final = try await service.transcribeLive(stream, permitted: { [weak self] in
                    await self?.permits(id) == true
                }, update: { [weak self] event in
                    await self?.update(event, id: id, stream: stream, english: english)
                })
                guard permits(id), !Task.isCancelled else { throw CancellationError() }
                transcript = final
                phase = .idle
                if !final.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    player.completeSpeechTurn()
                }
            } catch {
                guard version == id else { return }
                SupportLog.shared.record(.live)
                microphoneDenied = (error as? AIFailure)?.kind == .permission
                    && AVAudioApplication.shared.recordPermission == .denied
                self.error = microphoneDenied
                    ? (english ? "Microphone is off. Turn it on for Speakly in Settings to use Live."
                               : "Micrô đang tắt. Bật micrô cho Speakly trong Cài đặt để dùng Live.")
                    : (error as? AIFailure)?.message(english: english) ??
                    (english ? "Live stopped. Check the microphone and connection." : "Live đã dừng. Kiểm tra mic và mạng.")
            }
            if version == id { cancel() }
        }
    }

    private func update(_ event: LiveProgress, id: UUID, stream: LiveInput, english: Bool) {
        guard permits(id) else { return }
        switch event {
        case .listening:
            do { try mic.start() } catch {
                self.error = english ? "Cannot start microphone." : "Không mở được mic."
                cancel()
                return
            }
            transcript = ""; interim = ""; reply = ""
            phase = .listening
            listeningSince = Date()
            producer = Task { [weak self, mic] in
                do { try await mic.stream(to: stream) }
                catch {
                    guard let self, version == id, !Task.isCancelled else { return }
                    self.error = english ? "No usable audio. Try again." : "Chưa nhận được âm thanh. Thử lại."
                    cancel()
                }
            }
        case .transcript(let final, let draft):
            transcript = final; interim = draft
        case .finishing:
            phase = .finishing
        }
    }
    func finish() {
        guard phase == .listening else { return }
        phase = .finishing
        mic.finish()
    }
    /// A call, headphones or leaving the app ended the turn. The words are gone, so say why.
    func interrupt(english: Bool) {
        // A reply is read aloud after the turn itself is over.
        speech.stopSpeaking(at: .immediate)
        guard phase != .idle else { return releaseSpeaker() }
        microphoneDenied = false
        // While Gemini is answering, the transcript is still on screen and can be sent again.
        let answering = phase == .responding
        cancel()
        if answering {
            error = english ? "Stopped waiting for the reply. You can send it again."
                            : "Đã dừng chờ trả lời. Bạn có thể gửi lại."
            return
        }
        error = english ? "Live was interrupted and the turn wasn’t kept. Start again when you’re ready."
                        : "Live bị gián đoạn nên lượt nói chưa được giữ lại. Bấm bật Live để nói lại."
    }

    func cancel() {
        version = UUID()
        listeningSince = nil
        if phase == .listening || phase == .finishing { transcript = "" }
        mic.close()
        job?.cancel(); producer?.cancel()
        job = nil; producer = nil
        if let input { Task { await input.abort() } }
        input = nil
        interim = ""
        phase = .idle
        speech.stopSpeaking(at: .immediate)
        releaseSpeaker()
    }
    func readReply() {
        // Never switch the session (or speak into the mic) while a turn is being captured.
        guard phase != .listening && phase != .finishing else { return }
        speech.stopSpeaking(at: .immediate)
        // The mic leaves the session in play-and-record (earpiece); speak through the speaker or headphones.
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        try? session.setActive(true)
        let line = AVSpeechUtterance(string: reply)
        line.voice = DeviceVoices.sample() ?? AVSpeechSynthesisVoice(language: "en-US")
        speech.speak(line)
        reading?.cancel()
        reading = Task { [weak self] in
            // A large voice can take a few seconds to load the first time; do not cut it off.
            for _ in 0..<40 where !Task.isCancelled && self?.speech.isSpeaking == false {
                try? await Task.sleep(for: .milliseconds(250))
            }
            while !Task.isCancelled, self?.speech.isSpeaking == true {
                try? await Task.sleep(for: .milliseconds(250))
            }
            if !Task.isCancelled { self?.releaseSpeaker() }
        }
    }

    /// Lets the learner's own music or podcast resume once the reply has been read.
    private func releaseSpeaker() {
        guard reading != nil else { return }
        reading?.cancel()
        reading = nil
        // A new turn owns the session now.
        guard phase != .listening && phase != .finishing else { return }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    func respond(_ client: any AIClient, english: Bool) {
        guard phase == .idle, !transcript.isEmpty else { return }
        let id = UUID()
        version = id
        error = ""
        microphoneDenied = false
        phase = .responding
        job = Task {
            defer { if id == version { phase = .idle; job = nil } }
            do {
                let config = await client.snapshot()
                guard permits(id), config.ready, config.primary == .gemini,
                      !config.useManagedText, !config.textFallback else {
                    if id == version {
                        error = english ? "Select personal Gemini and turn off text fallback to send only to Google."
                                        : "Chọn Gemini cá nhân và tắt dự phòng văn bản để chỉ gửi Google."
                    }
                    return
                }
                // Text generation always asks the provider for JSON, so request one field and read it.
                let answer = try await client.generate(
                    system: LiveReply.system,
                    user: "Question: " + question + "\nLearner: " + transcript, revision: config.revision)
                guard permits(id), !Task.isCancelled else { return }
                guard let spoken = LiveReply.text(answer.text) else { throw AIFailure(.schema) }
                reply = spoken
                readReply()
            } catch {
                if version == id {
                    self.error = (error as? AIFailure)?.message(english: english) ??
                        (english ? "No reply. Try again." : "Chưa có phản hồi. Thử lại.")
                }
            }
        }
    }
}

private struct LiveConversation: View {
    let prompt: String
    let english: Bool
    let ai: any AIClient
    let player: PracticeModel
    @Binding var visitedSettings: Bool
    @State private var turn = LiveTurn()
    /// nil until the first snapshot; Live needs the learner's own Gemini key.
    @State private var available: Bool?
    @Environment(\.speaklyAISettingsEpoch) private var aiEpoch
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }
    var body: some View {
        NavigationStack {
            SpeaklyForm {
                Section(t("Câu hỏi", "Question")) { Text(verbatim: turn.question) }
                Section {
                    Text(t("Live gửi giọng nói tới Google Gemini (tối đa 45 giây) bằng khóa của bạn. Không lưu bản thu.",
                           "Live streams your voice to Google Gemini (up to 45 s) with your key. Audio is not saved."))
                    if available == false && turn.phase == .idle {
                        Text(t("Live cần khóa Gemini của bạn làm dịch vụ chính, AI đang bật, và tắt AI thử nghiệm cùng dự phòng văn bản.",
                               "Live needs your own Gemini key as the main service, with AI on, and trial AI and text fallback off."))
                            .accessibilityIdentifier("live.unavailable")
                        NavigationLink(t("Mở Cài đặt AI", "Open AI settings")) {
                            ManagedAISettingsScreen(english: english, ai: ai)
                                .onAppear { visitedSettings = true }
                                .onDisappear { Task { await refreshAvailability() } }
                        }
                        .accessibilityIdentifier("live.settings")
                    } else if turn.phase == .idle {
                        Button(t("Đồng ý gửi giọng nói và bật Live", "Allow audio streaming and start Live")) {
                            turn.begin(ai, english: english, player: player)
                        }
                        .disabled(available != true)
                        .accessibilityIdentifier("live.start")
                    } else {
                        if turn.phase == .listening {
                            TimelineView(.periodic(from: turn.listeningSince ?? Date(), by: 1)) { context in
                                let spoken = Int(context.date.timeIntervalSince(turn.listeningSince ?? context.date))
                                Label(t("Đang nghe, bạn nói đi · ", "Listening, go ahead · ") + "\(min(45, max(0, spoken)))/45 s",
                                      systemImage: "waveform")
                                    .foregroundStyle(SpeaklyWeb.accentDark).monospacedDigit()
                            }
                            .accessibilityIdentifier("live.listening")
                            Button(t("Kết thúc lượt nói", "Finish speaking")) { turn.finish() }
                        } else {
                            ProgressView(turn.phase == .finishing ? t("Đang chốt lời…", "Finishing…") :
                                turn.phase == .responding ? t("Đang trả lời…", "Responding…") : t("Đang kết nối…", "Connecting…"))
                        }
                        Button(t("Hủy", "Cancel"), role: .cancel) { turn.cancel() }
                    }
                    if !turn.error.isEmpty {
                        Text(turn.error).foregroundStyle(SpeaklyWeb.danger).accessibilityIdentifier("live.error")
                        if turn.microphoneDenied {
                            OpenAppSettingsButton(english: english, identifier: "live.error.settings")
                        }
                    }
                }
                if !turn.interim.isEmpty {
                    Section(t("Tạm thời", "Draft")) { Text(verbatim: turn.interim).foregroundStyle(SpeaklyWeb.muted) }
                }
                if !turn.transcript.isEmpty {
                    Section(t("Bạn đã nói", "You said")) {
                        Text(verbatim: turn.transcript)
                        if turn.phase == .idle && turn.reply.isEmpty {
                            Button(t("Gửi câu hỏi và lời trên tới Gemini để nghe trả lời", "Send question and transcript to Gemini for a spoken reply")) {
                                turn.respond(ai, english: english)
                            }
                        }
                    }
                }
                if !turn.reply.isEmpty {
                    Section(t("Gemini trả lời", "Gemini reply")) {
                        Text(verbatim: turn.reply)
                        Button(t("Nghe lại bằng giọng máy", "Replay device voice")) { turn.readReply() }
                        Button(t("Tiếp tục với câu này", "Continue with this question")) {
                            turn.cancel()
                            turn.question = turn.reply
                            turn.reply = ""; turn.transcript = ""
                        }
                    }.disabled(turn.phase != .idle)
                }
            }
            .privacySensitive()
            .navigationTitle(t("Hội thoại Live", "Live conversation"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button(t("Đóng", "Close")) { turn.cancel(); dismiss() } }
        }
        .onAppear { if turn.question.isEmpty { turn.question = prompt } }
        .task(id: aiEpoch) { await refreshAvailability() }
        .interactiveDismissDisabled(turn.phase != .idle)
        .onDisappear { turn.cancel() }
        .onChange(of: phase) { _, state in
            if state == .background || (state == .inactive && turn.phase != .permission) { turn.interrupt(english: english) }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).receive(on: RunLoop.main)) { event in
            // The end of an interruption is not another one.
            if event.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue {
                turn.interrupt(english: english)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification).receive(on: RunLoop.main)) { event in
            // Only a device actually connected or removed ends the turn. Category and
            // configuration changes also follow Live's own switch to recording.
            let ended: Set<AVAudioSession.RouteChangeReason> = [.newDeviceAvailable, .oldDeviceUnavailable,
                                                                .noSuitableRouteForCategory]
            if let raw = event.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
               let reason = AVAudioSession.RouteChangeReason(rawValue: raw), ended.contains(reason) { turn.interrupt(english: english) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVAudioEngineConfigurationChange).receive(on: RunLoop.main)) { _ in
            // The microphone engine stopped itself (for example a sample-rate change).
            if turn.phase == .listening || turn.phase == .finishing { turn.interrupt(english: english) }
        }
        .keepScreenAwake(turn.phase == .listening)
    }

    private func refreshAvailability() async {
        let state = await ai.snapshot()
        guard !Task.isCancelled else { return }
        available = LiveTurn.canReply(state)
            && LiveInput(state: state, confirmedLiveSending: true, exercise: .sentence) != nil
    }
}
