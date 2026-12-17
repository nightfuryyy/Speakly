#if os(iOS)
import SpeaklyCore
import SwiftUI

struct AdvancedContrastView: View {
    let pair: AdvancedPack.Contrast
    let english: Bool
    let player: PronunciationPlayback
    @State private var index = 0
    @State private var correct = 0
    @State private var target = Int.random(in: 0...1)
    @State private var heard = false
    @State private var choice: Int?

    private var frame: AdvancedPack.Round { pair.rounds[index] }
    private var sample: PronunciationSample { .init(text: frame.words[target]) }

    var body: some View {
        Section(english ? "Which word did you hear?" : "Bạn vừa nghe thấy từ nào?") {
            Text("\(index + 1) / \(pair.rounds.count)").font(.headline)
            if let choice {
                Label(choice == target ? (english ? "Correct" : "Chính xác")
                        : (english ? "Listen to the contrast" : "Nghe lại để phân biệt"),
                      systemImage: choice == target ? "checkmark.circle" : "ear")
                Text((english ? "Matched: " : "Số câu đúng: ") + "\(correct) / \(index + 1)")
                Text((english ? "Target: " : "Từ vừa nghe: ") + frame.words[target]).font(.title3.bold())
                ForEach(frame.words.indices, id: \.self) { side in
                    Button(frame.words[side] + "   /" + frame.before + pair.phones[side] + frame.after + "/") {
                        player.play(.init(text: frame.words[side]))
                    }
                    .disabled(player.busy)
                }
            } else {
                Button(english ? "Play the word" : "Nghe từ", systemImage: "headphones") {
                    player.play(sample) { heard = true }
                }
                .accessibilityIdentifier("advanced.contrast.play")
                VoiceNotice(english: english, player: player)
                if heard {
                    let step = index
                    ForEach(frame.words.indices, id: \.self) { side in
                        Button(frame.words[side]) {
                            guard index == step, choice == nil, player.state == .idle else { return }
                            choice = side
                            if side == target { correct += 1 }
                        }
                        .disabled(player.state != .idle)
                        .accessibilityIdentifier("advanced.contrast.pick.\(side)")
                    }
                } else if player.error != nil {
                    Text(english ? "Install a US English voice for the listening quiz."
                                 : "Cài giọng Anh Mỹ để luyện nghe phân biệt.")
                    ForEach(frame.words.indices, id: \.self) { side in
                        Text(frame.words[side] + "   /" + frame.before + pair.phones[side] + frame.after + "/")
                    }
                }
            }
        }
        if choice != nil {
            Section(english ? "Say it and compare" : "Tự nói và đối chiếu") {
                SelfComparison(english: english, player: player, sample: sample, seconds: 6)
            }
            if index + 1 < pair.rounds.count {
                Button(english ? "Try another pair" : "Thử cặp từ mới") {
                    guard index + 1 < pair.rounds.count, choice != nil, !player.busy else { return }
                    player.cancel(clear: true)
                    index += 1
                    target = Int.random(in: 0...1)
                    heard = false
                    choice = nil
                }
                .disabled(player.busy)
            }
        }
    }
}

struct AdvancedEchoView: View {
    let unit: AdvancedPack.Echo
    let english: Bool
    let player: PronunciationPlayback
    let shadow: (any AdvancedShadow)?
    @State private var index = 0
    @State private var heard = false
    @State private var checked = false
    private var line: AdvancedPack.EchoStep { unit.steps[index] }
    private var sample: PronunciationSample { .init(text: line.text) }

    private var instruction: String {
        switch line.mode {
        case .echo: english ? "Listen to the whole chunk, then repeat." : "Nghe hết cụm rồi nhắc lại."
        case .shadow: english ? "Use headphones. Stay one beat behind the voice."
                              : "Đeo tai nghe. Nói sau mẫu một nhịp, không dừng giữa các cụm."
        case .solo: english ? "No model this time. Apply the same rhythm to a new sentence."
                            : "Lần này không có mẫu. Giữ cách ngắt hoặc nhấn khi nói câu mới."
        }
    }

    var body: some View {
        Section("\(index + 1) / \(unit.steps.count)") {
            Text(instruction)
            Text(line.text).font(.title3.weight(.semibold))
            if let stress = line.stress {
                Label((english ? "Stress: " : "Nhấn rõ: ") + stress, systemImage: "waveform")
            } else if let pause = line.pause {
                Label((english ? "Pause after: " : "Ngắt nhẹ sau: ") + pause, systemImage: "pause")
            } else {
                Text(english ? "Keep the words together." : "Nói liền cụm, đừng ngắt giữa các từ.")
            }
        }
        Section {
            if line.mode != .solo {
                Button(english ? "Hear the model" : "Nghe mẫu", systemImage: "headphones") {
                    player.play(sample) { heard = true }
                }
                .disabled(player.busy)
                .accessibilityIdentifier("advanced.echo.play")
            }
            if line.mode == .shadow {
                AdvancedCapture(english: english, player: player, seconds: 20, shadow: shadow, track: line.text)
            } else if line.mode == .solo {
                AdvancedCapture(english: english, player: player, seconds: 12)
                Toggle(english ? "I used the same stress or pause." : "Tôi đã nhấn hoặc ngắt đúng chỗ.", isOn: $checked)
                if checked {
                    Text(english ? "Try a different situation next." : "Đổi tình huống để luyện câu khác.")
                }
            } else if heard {
                AdvancedCapture(english: english, player: player, seconds: 12, track: line.text)
            } else {
                VoiceNotice(english: english, player: player)
            }
        }
        if index + 1 < unit.steps.count {
            Button(nextTitle) {
                guard index + 1 < unit.steps.count, !player.busy else { return }
                shadow?.stop()
                player.cancel(clear: true)
                index += 1
                heard = false
            }
            .disabled(player.busy || (line.mode == .echo && !heard && player.error == nil))
            .accessibilityIdentifier("advanced.echo.next")
        }
    }

    private var nextTitle: String {
        guard index + 1 < unit.steps.count else { return "" }
        switch unit.steps[index + 1].mode {
        case .echo: return english ? "Next chunk" : "Cụm tiếp theo"
        case .shadow: return english ? "Shadow the whole sentence" : "Thử shadowing cả câu"
        case .solo: return english ? "Try a new sentence" : "Tự nói câu mới"
        }
    }
}
#endif
