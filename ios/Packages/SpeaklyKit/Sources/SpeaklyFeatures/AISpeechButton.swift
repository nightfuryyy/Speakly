#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// Optional, explicit cloud speech. Keep the normal offline play action.
/// Does not enqueue a network operation on appearance, scrolling or updates.
public struct AISpeechButton: View {
    let english: Bool
    let session: any AIClient
    let text: String
    @State private var state = AIState()
    @State private var operation: Task<Void, Never>?
    @State private var token = UUID()
    @State private var notice = ""
    @Environment(\.scenePhase) private var phase

    public init(english: Bool, session: any AIClient, text: String) {
        self.english = english
        self.session = session
        self.text = text
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if state.ready, let voice = state.voice, voice.vendor == state.primary {
                if operation != nil || voice.accepts(text) {
                    let playing = operation != nil
                    let read = (english ? "Read with " : "Đọc bằng ") + voice.vendor.title + " · " + voice.rawValue
                    let stop = english ? "Stop AI voice" : "Dừng giọng AI"
                    Button {
                        if operation == nil { play() } else { cancel() }
                    } label: {
                        Label(playing ? stop : read, systemImage: playing ? "stop.fill" : "speaker.wave.2")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(playing ? stop : read)
                    .accessibilityIdentifier(playing ? "ai.voice.stop" : "ai.voice.play")
                    Text(english ? "Tap to send this text to \(state.destination). Uses quota."
                                 : "Bấm để gửi đoạn chữ này đến \(state.destination). Có dùng hạn mức.")
                        .font(.footnote)
                        .foregroundStyle(SpeaklyWeb.muted)
                } else {
                    Text(english ? "Enter 1–\(voice.limit) characters for this voice."
                                 : "Chọn đoạn dài 1–\(voice.limit) ký tự cho giọng này.")
                        .font(.footnote)
                }
                if !notice.isEmpty { Text(notice).font(.footnote) }
            }
        }
        .buttonStyle(.borderless)
        .task(id: text) {
            cancel()
            let latest = await session.snapshot()
            if !Task.isCancelled { state = latest }
        }
        .onDisappear { cancel() }
        .onChange(of: phase) { _, new in if new == .background { cancel() } }
    }

    private func play() {
        guard operation == nil, let voice = state.voice, voice.accepts(text), phase == .active else { return }
        notice = ""
        let id = token
        let revision = state.revision
        let input = text
        operation = Task { @MainActor in
            do { try await session.speak(text: input, revision: revision) }
            catch {
                if !Task.isCancelled && id == token {
                    notice = ((error as? AIFailure) ?? AIFailure(.audio)).message(english: english)
                }
            }
            let latest = await session.snapshot()
            guard !Task.isCancelled, id == token else { return }
            state = latest
            operation = nil
        }
    }

    private func cancel() {
        token = UUID()
        operation?.cancel()
        operation = nil
        notice = ""
    }
}
#endif
