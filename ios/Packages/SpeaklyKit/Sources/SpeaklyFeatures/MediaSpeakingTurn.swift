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
                    // Same recorder as the sound drills: Stop, slow sample and a reason for every failure.
                    SelfComparison(english: english, player: player, sample: PronunciationSample(text: text), seconds: 45)
                } footer: {
                    Text(english ? "Only this device. Closing discards the recording."
                                 : "Chỉ trên máy. Đóng để bỏ bản thu.")
                }
            }
            .navigationTitle(english ? "Speak this line" : "Nói theo câu")
            .toolbar { Button(english ? "Done" : "Xong") { dismiss() } }
        }
        // The first microphone prompt makes the app inactive; only leaving it ends the take, and keeps it.
        .onChange(of: phase) { _, state in if state == .background { player.suspend() } }
        .interactiveDismissDisabled(player.busy)
        .onDisappear { player.cancel(clear: true) }
    }
}
#endif
