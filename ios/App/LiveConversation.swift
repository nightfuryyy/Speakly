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
    @State private var open = false
    var body: some View {
        Button { open = true } label: {
            Label(english ? "Live conversation" : "Hội thoại Live", systemImage: "waveform.circle")
                .frame(minHeight: 44)
        }
        .accessibilityIdentifier("conversation.live")
        .sheet(isPresented: $open) {
            LiveConversation(prompt: prompt, english: english, ai: ai, player: player)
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
    var question = ""
    private var version = UUID()
    private var input: LiveInput?
    private var mic = LiveMicrophone()
    private var job: Task<Void, Never>?
    private var producer: Task<Void, Never>?
    private let speech = AVSpeechSynthesizer()

    private func permits(_ id: UUID) -> Bool {
        id == version && UIApplication.shared.applicationState == .active && phase != .idle
    }

    func begin(_ client: any AIClient, english: Bool, player: PracticeModel) {
        guard phase == .idle else { return }
        speech.stopSpeaking(at: .immediate)
        let id = UUID()
        version = id
        let capture = LiveMicrophone()
        mic = capture
        phase = .permission
        error = ""
        job = Task { [self] in
            do {
                let config = await client.snapshot()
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
                self.error = (error as? AIFailure)?.message(english: english) ??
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
    func cancel() {
        version = UUID()
        if phase == .listening || phase == .finishing { transcript = "" }
        mic.close()
        job?.cancel(); producer?.cancel()
        job = nil; producer = nil
        if let input { Task { await input.abort() } }
        input = nil
        interim = ""
        phase = .idle
        speech.stopSpeaking(at: .immediate)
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
        line.voice = AVSpeechSynthesisVoice(language: "en-US")
        speech.speak(line)
    }
    func respond(_ client: any AIClient, english: Bool) {
        guard phase == .idle, !transcript.isEmpty else { return }
        let id = UUID()
        version = id
        error = ""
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
    @State private var turn = LiveTurn()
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
                    if turn.phase == .idle {
                        Button(t("Đồng ý gửi giọng nói và bật Live", "Allow audio streaming and start Live")) {
                            turn.begin(ai, english: english, player: player)
                        }.accessibilityIdentifier("live.start")
                    } else {
                        if turn.phase == .listening {
                            Button(t("Kết thúc lượt nói", "Finish speaking")) { turn.finish() }
                        } else {
                            ProgressView(turn.phase == .finishing ? t("Đang chốt lời…", "Finishing…") :
                                turn.phase == .responding ? t("Đang trả lời…", "Responding…") : t("Đang kết nối…", "Connecting…"))
                        }
                        Button(t("Hủy", "Cancel"), role: .cancel) { turn.cancel() }
                    }
                    if !turn.error.isEmpty { Text(turn.error).foregroundStyle(.secondary) }
                }
                if !turn.interim.isEmpty {
                    Section(t("Tạm thời", "Draft")) { Text(verbatim: turn.interim).foregroundStyle(.secondary) }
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
        .onAppear { turn.question = prompt }
        .onDisappear { turn.cancel() }
        .onChange(of: phase) { _, state in
            if state == .background || (state == .inactive && turn.phase != .permission) { turn.cancel() }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).receive(on: RunLoop.main)) { _ in turn.cancel() }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification).receive(on: RunLoop.main)) { event in
            // Only a device actually connected or removed ends the turn. Category and
            // configuration changes also follow Live's own switch to recording.
            let ended: Set<AVAudioSession.RouteChangeReason> = [.newDeviceAvailable, .oldDeviceUnavailable,
                                                                .noSuitableRouteForCategory]
            if let raw = event.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
               let reason = AVAudioSession.RouteChangeReason(rawValue: raw), ended.contains(reason) { turn.cancel() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .AVAudioEngineConfigurationChange).receive(on: RunLoop.main)) { _ in
            // The microphone engine stopped itself (for example a sample-rate change).
            if turn.phase == .listening || turn.phase == .finishing { turn.cancel() }
        }
    }
}
