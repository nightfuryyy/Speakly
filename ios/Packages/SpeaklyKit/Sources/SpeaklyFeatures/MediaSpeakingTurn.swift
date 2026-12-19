#if os(iOS)
import SpeaklyCore
import SwiftUI

/// Speech practice stays in its own sheet: sample playback is stopped before it is presented.
struct MediaSpeakingTurn: View {
    let text: String
    let english: Bool
    @State private var player: PronunciationPlayback
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase

    init(text: String, english: Bool, source: any MediaSpeakingSource) {
        self.text = text; self.english = english
        _player = State(initialValue: PronunciationPlayback(source.makeMediaSpeakingAudio()))
    }

    var body: some View {
        NavigationStack {
            Form {
                Text(verbatim: text).font(.title3).privacySensitive()
                Section {
                    Button(english ? "Hear the device voice" : "Nghe giọng máy") {
                        player.play(PronunciationSample(text: text))
                    }.disabled(player.busy)
                    if player.state == .recording {
                        Button(english ? "Stop recording" : "Dừng ghi") { player.finish() }
                    } else {
                        Button(english ? "Record" : "Ghi âm") { player.record(seconds: 45) }
                            .disabled(player.busy)
                    }
                    if player.state == .requesting || player.state == .saving { ProgressView() }
                    if player.hasTake {
                        Button(english ? "Listen to my recording" : "Nghe lại bản thu") { player.replay() }
                            .disabled(player.busy)
                    }
                    if player.error != nil {
                        Text(english ? "Recording or playback is unavailable. You can still listen and practice."
                                     : "Chưa ghi hoặc phát được. Bạn vẫn có thể nghe mẫu và tự luyện.")
                    }
                } footer: {
                    Text(english ? "Only this device, up to 45 seconds. Closing discards the recording."
                                 : "Chỉ trên máy, tối đa 45 giây. Đóng để bỏ bản thu.")
                }
            }
            .navigationTitle(english ? "Speak this line" : "Nói theo câu")
            .toolbar { Button(english ? "Done" : "Xong") { dismiss() } }
        }
        .onChange(of: phase) { _, state in if state != .active { player.cancel() } }
        .onDisappear { player.cancel(clear: true) }
    }
}
#endif
