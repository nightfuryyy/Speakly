#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

struct MediaPhrasePicker: View {
    let phrase: MediaPhrase
    let english: Bool
    @Binding var selection: ClosedRange<Int>?

    var body: some View {
        if phrase.words.count > 1 {
            DisclosureGroup(english ? "Word or phrase" : "Từ hoặc cụm từ") {
                if let sample = phrase.text(in: phrase.suggestion) {
                    Button((english ? "Suggested: " : "Gợi ý: ") + sample) {
                        selection = phrase.suggestion
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("media.phrase.suggestion")
                }
                Picker(english ? "First word" : "Từ đầu", selection: Binding(
                    get: { selection?.lowerBound ?? -1 },
                    set: { index in selection = index < 0 ? nil : index...index }
                )) {
                    Text(english ? "Whole line" : "Cả câu").tag(-1)
                    ForEach(phrase.words.indices, id: \.self) { i in
                        Text(verbatim: "\(i + 1). \(phrase.words[i])").tag(i)
                    }
                }
                if let range = selection, let text = phrase.text(in: range) {
                    Picker(english ? "Last word" : "Từ cuối", selection: Binding(
                        get: { range.upperBound },
                        set: { last in selection = range.lowerBound...max(range.lowerBound, last) }
                    )) {
                        ForEach(range.lowerBound..<phrase.words.count, id: \.self) { i in
                            Text(verbatim: "\(i + 1). \(phrase.words[i])").tag(i)
                        }
                    }
                    Text(verbatim: text).privacySensitive()
                }
            }
        }
    }
}

/// Speech practice stays in its own sheet: sample playback is stopped before it is presented.
struct MediaSpeakingTurn: View {
    let text: String
    let english: Bool
    @State private var player: PronunciationPlayback
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase

    init(text: String, english: Bool, source: any MediaSpeakingSource, progress: ReviewModel?) {
        self.text = text; self.english = english
        _player = State(initialValue: PronunciationPlayback(source.makeMediaSpeakingAudio()) {
            progress?.change(.practice(nil, SpeakingStats.localDay(Date())))
        })
    }

    var body: some View {
        NavigationStack {
            SpeaklyForm {
                Text(verbatim: text).font(SpeaklyWeb.readingFont).privacySensitive()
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
