#if os(iOS)
import Foundation
import SpeaklyCore
import SwiftUI

private struct ListeningControls: View {
    let lines: [String]
    let english: Bool
    let player: PronunciationPlayback
    let finished: Bool
    @Binding var blind: Bool
    let onHeard: @MainActor () -> Void
    @State private var slow = false
    @State private var progress = 0

    // Short sentences keep the device voice below the per-utterance watchdog.
    // Never unlock the quiz after a failed, interrupted or partial play.
    private func play(_ line: Int = 0) {
        guard lines.indices.contains(line) else { return }
        progress = line
        player.play(.init(text: lines[line]), slow: slow) {
            progress = line + 1
            if line + 1 < lines.count {
                play(line + 1)
            } else if !finished {
                onHeard()
            }
        }
    }

    var body: some View {
        Section {
            if player.state == .idle {
                Button(english ? "Listen" : "Nghe đoạn này", systemImage: "headphones") { play() }
                    .accessibilityIdentifier("advanced.listen")
                Toggle(english ? "Slow voice" : "Đọc chậm", isOn: $slow)
                if finished {
                    Button(english ? (blind ? "Show results" : "Listen without text")
                            : (blind ? "Xem lại kết quả" : "Nghe lại không nhìn chữ")) {
                        blind.toggle()
                        if blind { play() }
                    }
                }
            } else {
                ProgressView(value: Double(progress), total: Double(lines.count)) {
                    Text(english ? "Listening" : "Đang nghe")
                }
            }
            VoiceNotice(english: english, player: player)
        }
    }
}

struct AdvancedMicroView: View {
    let clip: AdvancedPack.Clip
    let english: Bool
    let player: PronunciationPlayback
    @State private var heard = false
    @State private var blind = false
    @State private var typed = ""
    @State private var comparison: AdvancedAlignment?
    @State private var failed = false

    var body: some View {
        Section {
            Text(english ? "Listen once before typing what you heard. Ignore case and punctuation."
                         : "Nghe một lượt rồi chép lại. Không cần chú ý chữ hoa và dấu câu.")
        }
        ListeningControls(lines: [clip.text], english: english, player: player,
                          finished: comparison != nil, blind: $blind) { heard = true }
        if let comparison {
            if !blind {
                Section(english ? "Words matched" : "Từ đúng") {
                    Text("\(comparison.matches) / \(comparison.total)")
                        .font(.title3.weight(.semibold))
                    Text(clip.text).textSelection(.enabled)
                    Text(clip.phrase).bold()
                    Text(clip.meaning.text(english))
                    if let credit = clip.attribution {
                        Text(english ? "Dialogue excerpt, read by the device." : "Trích lời thoại, đọc bằng giọng máy.")
                        Text("\(credit.title) · \(credit.credit)").font(.footnote)
                        if let source = URL(string: credit.source), let terms = URL(string: credit.licenseUrl) {
                            Link(english ? "Original film" : "Phim gốc", destination: source)
                            Link(credit.license, destination: terms)
                        }
                    }
                }
                ForEach(comparison.gaps.indices, id: \.self) { i in
                    AdvancedGapCorrection(gap: comparison.gaps[i], english: english)
                }
            }
        } else if heard || player.error != nil {
            Section {
                TextField(english ? "What did you hear?" : "Bạn nghe được gì?", text: $typed, axis: .vertical)
                    .lineLimit(3...8)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .accessibilityIdentifier("advanced.input")
                if typed.utf16.count > 400 || failed {
                    Text(english ? "Use up to 400 characters." : "Nhập tối đa 400 ký tự.")
                }
                Button(english ? (typed.isEmpty ? "Show transcript" : "Check my answer")
                        : (typed.isEmpty ? "Xem lời bài nghe" : "Đối chiếu")) {
                    do {
                        comparison = try AdvancedAlignment(clip: clip, typed: typed)
                    } catch {
                        failed = true
                    }
                }
                .disabled(player.state != .idle || typed.utf16.count > 400)
                .accessibilityIdentifier("advanced.check")
            }
        }
    }
}

private struct AdvancedGapCorrection: View {
    let gap: AdvancedAlignment.Gap
    let english: Bool
    @State private var reason = 0

    var body: some View {
        Section(english ? "What tripped you up?" : "Bạn vướng ở đâu?") {
            if !gap.actual.isEmpty {
                Text((english ? "You wrote: " : "Bạn gõ: ") + gap.actual)
            }
            if !gap.expected.isEmpty {
                Text((english ? "Target: " : "Lời đúng: ") + gap.expected).bold()
            } else {
                Text(english ? "Extra words" : "Thừa từ")
            }
            Picker(english ? "Reason" : "Lý do", selection: $reason) {
                Text(english ? "Choose" : "Chọn").tag(0)
                Text(english ? "Missed sounds" : "Không nghe ra").tag(1)
                Text(english ? "Unknown words" : "Chưa biết từ").tag(2)
                Text(english ? "Spelling" : "Sai chính tả").tag(3)
            }
            if reason == 1 {
                Text(english ? "Try slow playback, then normal speed." : "Nghe chậm, sau đó nghe ở tốc độ thường.")
            } else if reason == 2 {
                Text(english ? "Make a new sentence using this phrase." : "Thử đặt một câu khác có cụm này.")
            } else if reason == 3 {
                Text(english ? "Hide the text, then type from memory." : "Ẩn lời rồi gõ lại từ trí nhớ.")
            }
        }
    }
}

struct AdvancedGistView: View {
    let story: AdvancedPack.Gist
    let english: Bool
    let player: PronunciationPlayback
    @State private var run = AdvancedGistRun()
    @State private var reveal = false
    @State private var blind = false
    @State private var readingOnly = false

    var body: some View {
        ListeningControls(lines: story.lines, english: english, player: player,
                          finished: run.complete, blind: $blind) { run.didHear() }
        if !blind {
            if run.complete {
                if run.assisted {
                    Text(english ? "Completed with the transcript." : "Đã dùng bản chép làm gợi ý.")
                }
                ForEach(story.questions.indices, id: \.self) { slot in
                    let question = story.questions[slot]
                    let pick = run.answers[slot]
                    Section(question.prompt.text(english)) {
                        Text(question.choices[pick].text(english))
                        if question.answer == pick {
                            Label(english ? "Correct" : "Chính xác", systemImage: "checkmark.circle")
                        } else {
                            Text((english ? "Answer: " : "Đáp án: ") + question.choices[question.answer].text(english))
                                .bold()
                        }
                        Text(question.evidence).italic()
                    }
                }
            } else {
                let step = run.answers.count
                let question = story.questions[step]
                Section(step == 0 ? (english ? "1/2 · Main idea" : "1/2 · Ý chính")
                                  : (english ? "2/2 · Detail" : "2/2 · Chi tiết")) {
                    Text(question.prompt.text(english)).bold()
                    if run.heard {
                        ForEach(question.choices.indices, id: \.self) { answer in
                            Button(question.choices[answer].text(english)) {
                                guard run.answers.count == step else { return }
                                run.select(answer)
                                reveal = false
                            }
                            .disabled(player.state != .idle)
                            .accessibilityIdentifier("advanced.gist.\(step).\(answer)")
                        }
                    } else if player.error != nil || readingOnly {
                        Button(english ? "Read instead" : "Chuyển sang đọc") {
                            readingOnly = true
                            run.didHear()
                            run.showTranscript()
                            reveal = true
                        }
                        .disabled(player.state != .idle)
                    } else {
                        Text(english ? "Listen before choosing." : "Nghe hết đoạn trước khi chọn.")
                    }
                }
            }
            if run.heard || run.complete {
                Button(english ? (reveal ? "Hide text" : "Read transcript") : (reveal ? "Ẩn lời" : "Xem bản chép")) {
                    reveal.toggle()
                    if reveal { run.showTranscript() }
                }
                if reveal { Text(story.lines.joined(separator: " ")) }
            }
        }
    }
}
#endif
