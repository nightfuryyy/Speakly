#if os(iOS)
import Foundation
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

struct AdvancedRetellView: View {
    let stories: [AdvancedPack.Story]
    let english: Bool
    let player: PronunciationPlayback
    @Binding var timing: Bool
    @State private var run = AdvancedRetell()
    @State private var notes = ["", "", ""]
    @State private var elapsed = 0
    @State private var paused = false
    @State private var clockTask: Task<Void, Never>?

    private var story: AdvancedPack.Story { stories[run.transfer ? 1 : 0] }
    private var editable: Bool { !timing && !paused && run.index == 0 && !run.finished && player.state == .idle }

    var body: some View {
        Section {
            if run.index == 0 && !run.finished {
                Picker(english ? "Pace" : "Nhịp luyện", selection: Binding(
                    get: { run.gentle },
                    set: { gentle in
                        guard editable else { return }
                        player.cancel(clear: true)
                        run = AdvancedRetell(gentle: gentle)
                        elapsed = 0
                    }
                )) {
                    Text("4–3–2").tag(false)
                    Text("30 s × 2").tag(true)
                }
                .disabled(!editable)
            }
            Text(run.transfer ? (english ? "Try a fresh topic without notes" : "Thử đề mới không dùng ghi chú")
                              : (english ? "Round \(run.index + 1)" : "Lượt \(run.index + 1)"))
                .font(.subheadline.weight(.semibold))
            Text(story.title[english ? 1 : 0]).font(.headline)
            Text(story.prompt)
            if !run.transfer {
                Text(english ? "Keep all three ideas. Cut details rather than speaking faster."
                             : "Giữ ba ý chính. Bỏ chi tiết thừa thay vì cố nói nhanh.")
            }
        }
        Section(english ? (run.finished ? "Which ideas did you cover?" : "Outline")
                        : (run.finished ? "Bạn đã nói đủ ý nào?" : "Dàn ý")) {
            ForEach(story.points.indices, id: \.self) { i in
                if run.finished {
                    Toggle(story.points[i], isOn: Binding(
                        get: { run.results[safeAdvancedIndex: run.index]?.checked.contains(i) ?? false },
                        set: { enabled in
                            guard let value = run.results[safeAdvancedIndex: run.index],
                                  enabled != value.checked.contains(i) else { return }
                            run.toggle(i)
                        }
                    ))
                } else {
                    Text(story.points[i])
                }
                if !run.transfer {
                    if editable {
                        TextField(english ? "Optional keywords" : "Từ khóa (không bắt buộc)", text: Binding(
                            get: { notes[i] }, set: { notes[i] = String($0.prefix(80)) }
                        ))
                        .accessibilityLabel(english ? "Note \(i + 1)" : "Ghi chú ý \(i + 1)")
                    } else if !notes[i].isEmpty {
                        Text(notes[i]).foregroundStyle(SpeaklyWeb.muted)
                    }
                }
            }
        }
        Section(english ? "Speak aloud" : "Kể thành tiếng") {
            Text(time(max(0, run.seconds - elapsed))).font(.largeTitle.monospacedDigit())
                .accessibilityIdentifier("advanced.retell.clock")
            if !run.finished {
                if timing {
                    Button(english ? "Finish this round" : "Kết thúc lượt này") { finish() }
                        .disabled(elapsed < 1 || player.state == .requesting || player.state == .saving)
                        .accessibilityIdentifier("advanced.retell.finish")
                    if player.state == .idle && elapsed < run.seconds {
                        Button(english ? "Record the time left" : "Ghi âm thời gian còn lại") {
                            player.record(seconds: max(1, run.seconds - elapsed), window: run.recordingWindow)
                        }.accessibilityIdentifier("advanced.retell.remaining")
                        if player.hasTake {
                            Text(english ? "A new recording replaces the one already made in this round."
                                         : "Thu tiếp sẽ thay bản thu đã có của lượt này.")
                                .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                        }
                    } else if player.state == .recording {
                        Button(english ? "Stop recording, keep the timer" : "Dừng ghi, vẫn bấm giờ") { player.finish() }
                            .accessibilityIdentifier("advanced.retell.stop")
                    }
                    Button(english ? "Cancel this round" : "Hủy lượt này") {
                        stopClock(resetElapsed: true)
                        player.cancel()
                    }
                } else if paused && elapsed > 0 {
                    Text(english ? "Paused during an interruption. Your outline notes are still here."
                                 : "Đã tạm dừng khi bị gián đoạn. Ghi chú dàn ý của bạn vẫn được giữ.")
                        .font(.callout).foregroundStyle(SpeaklyWeb.muted)
                    Button(english ? "Resume timer" : "Tiếp tục bấm giờ", systemImage: "play.fill") { start(resuming: true) }
                        .disabled(player.state != .idle)
                        .accessibilityIdentifier("advanced.retell.resume")
                    Button(english ? "Finish this round" : "Kết thúc lượt này") { finish(allowPaused: true) }
                        .disabled(player.state == .requesting || player.state == .saving)
                        .accessibilityIdentifier("advanced.retell.finish")
                    Button(english ? "Start over" : "Bắt đầu lại") {
                        stopClock(resetElapsed: true)
                        player.cancel(clear: true)
                    }
                } else if player.state == .requesting {
                    ProgressView(english ? "Waiting for microphone…" : "Đang chờ micrô…")
                    Button(english ? "Cancel" : "Hủy") { player.cancel() }
                } else {
                    Button(english ? "Start timer" : "Bắt đầu bấm giờ", systemImage: "timer") { start() }
                        .disabled(player.state != .idle)
                        .accessibilityIdentifier("advanced.retell.start")
                    Button(english ? "Record this round" : "Ghi âm trọn lượt", systemImage: "mic.fill") {
                        guard !timing, player.state == .idle else { return }
                        // Start the clock only after permission and the input tap are ready.
                        player.record(seconds: run.seconds, window: run.recordingWindow) { start() }
                    }.disabled(player.state != .idle)
                     .accessibilityIdentifier("advanced.retell.record")
                    Text(english
                        ? "The timer works without a microphone. Recording can cover the full \(time(run.seconds))."
                        : "Bấm giờ không cần micrô. Bạn có thể ghi trọn lượt \(time(run.seconds)).")
                }
            }
            if player.hasTake && !timing && !player.busy {
                Button(english ? "Replay this take" : "Nghe lại lượt này") { player.replay() }
                    .accessibilityIdentifier("advanced.retell.replay")
            }
            if player.state == .recording {
                Label(english ? "Recording locally" : "Đang ghi trên máy", systemImage: "mic.fill")
                    .accessibilityIdentifier("advanced.retell.recording")
            } else if player.state == .saving {
                ProgressView(english ? "Preparing recording…" : "Đang chuẩn bị bản ghi…")
            }
            VoiceNotice(english: english, player: player)
            Text(english ? "For replay only; nothing is sent." : "Chỉ để nghe lại, không gửi đi.")
                .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
        }
        .onChange(of: timing) { _, active in
            // The exercise turns timing off when the app or tab is left. Never tie this to a
            // row disappearing: that also happens on scrolling.
            if !active && !run.finished && clockTask != nil { pauseClock() }
        }
        // Unplugged headset or a call while recording: hold the clock too.
        .onChange(of: player.errorStamp) { _, _ in
            if timing && player.error == .interrupted { timing = false }
        }
        if !run.results.isEmpty {
            Section(english ? "Compare rounds" : "So sánh các lượt") {
                ForEach(run.results.indices, id: \.self) { i in
                    let result = run.results[i]
                    Text("\(i + 1) · \(time(result.seconds)) · \(result.checked.count)/3")
                }
                if run.finished && !run.transfer {
                    Button(run.index + 1 == run.limits.count - 1
                           ? (english ? "Try a fresh topic" : "Thử đề mới")
                           : (english ? "Next round" : "Lượt tiếp theo")) {
                        player.cancel(clear: true)
                        run.advance()
                        elapsed = 0
                    }
                    .disabled(player.busy)
                    .accessibilityIdentifier("advanced.retell.next")
                }
                if run.finished && run.transfer {
                    Text(english ? "Which opening or ending would you reuse?"
                                 : "Lần sau bạn muốn dùng lại cách mở đầu hay kết thúc nào?")
                }
            }
        }
    }

    private func time(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private func start(resuming: Bool = false) {
        guard !timing, !run.finished, player.state == .idle || player.state == .recording else { return }
        if resuming { player.cancel() }  // Clears the old interruption notice, keeps the take.
        let baseElapsed = resuming ? elapsed : 0
        elapsed = baseElapsed
        paused = false
        timing = true
        let start = ContinuousClock.now
        clockTask = Task { @MainActor in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
                if Task.isCancelled { return }
                // The exercise turned timing off: keep the time even if this row is not on screen.
                guard timing else { return pauseClock() }
                let now = ContinuousClock.now
                elapsed = min(run.seconds, baseElapsed + Int((now - start).components.seconds))
                if elapsed >= run.seconds {
                    finish()
                    return
                }
            }
        }
    }

    private func finish(allowPaused: Bool = false) {
        guard (timing || (allowPaused && paused)), elapsed > 0 else { return }
        if player.state == .recording { player.finish() }
        if player.state == .requesting || player.state == .playback { player.cancel() }
        run.finish(elapsed: elapsed)
        stopClock(resetElapsed: false)
    }

    private func pauseClock() {
        clockTask?.cancel()
        clockTask = nil
        timing = false
        paused = elapsed > 0 && !run.finished
    }

    private func stopClock(resetElapsed: Bool = true) {
        clockTask?.cancel()
        clockTask = nil
        timing = false
        paused = false
        if resetElapsed && !run.finished { elapsed = 0 }
    }
}

private extension Array {
    subscript(safeAdvancedIndex i: Int) -> Element? {
        indices.contains(i) ? self[i] : nil
    }
}

struct AdvancedGapView: View {
    let english: Bool
    let player: PronunciationPlayback
    @State private var dialogue: AdvancedConversation
    @State private var reveal = false

    init(scene: AdvancedPack.Scene, english: Bool, player: PronunciationPlayback) {
        self.english = english
        self.player = player
        _dialogue = State(initialValue: AdvancedConversation(scene))
    }

    private var action: String {
        switch dialogue.path.count {
        case 0: english ? "Ask for the missing detail" : "Hỏi thông tin còn thiếu"
        case 1: english ? "Propose a plan that works for both" : "Đề xuất phương án phù hợp cả hai"
        default: english ? "Confirm the agreement" : "Nhắc lại thỏa thuận để xác nhận"
        }
    }

    var body: some View {
        Section(dialogue.role == 0 ? (english ? "First role" : "Vai đầu") : (english ? "Roles reversed" : "Đổi vai")) {
            Text(dialogue.current.brief[english ? 1 : 0])
            ForEach(dialogue.path.indices, id: \.self) { index in
                Text(dialogue.path[index].line)
                if dialogue.path[index].reply != dialogue.partner {
                    Text(dialogue.path[index].reply).foregroundStyle(SpeaklyWeb.muted)
                }
            }
            Text(dialogue.partner).font(.headline)
            Button(english ? "Hear the other person" : "Nghe người đối thoại", systemImage: "speaker.wave.2") {
                player.play(.init(text: dialogue.partner))
            }
            .disabled(player.busy)
        }
        if dialogue.done {
            Section {
                Label(english ? "Agreement confirmed" : "Hai bên đã thống nhất", systemImage: "checkmark.circle")
                VoiceNotice(english: english, player: player)
                if dialogue.role == 0 {
                    Button(english ? "Swap roles with a new constraint" : "Đổi vai với điều kiện mới") {
                        player.cancel(clear: true)
                        dialogue.swap()
                        reveal = false
                    }
                    .accessibilityIdentifier("advanced.gap.swap")
                }
            }
        } else {
            let step = dialogue.path.count
            Section("\(step + 1)/3 · \(action)") {
                Text(english ? "Speak first, then choose a line. Your partner responds to that choice, not the recording."
                             : "Nói trước rồi chọn câu gần với ý bạn. Người đối thoại phản hồi theo lựa chọn, không theo bản ghi.")
                AdvancedCapture(english: english, player: player, seconds: 45)
                if dialogue.retry != nil {
                    Text(english ? "Not quite. Read the reply and try again." : "Chưa khớp. Đọc phản hồi và thử lại.")
                        .accessibilityIdentifier("advanced.gap.retry")
                }
                if reveal || player.hasTake {
                    ForEach(dialogue.options.indices, id: \.self) { i in
                        let option = dialogue.options[i]
                        Button(option.line) {
                            guard step == dialogue.path.count, !player.busy else { return }
                            player.cancel()
                            dialogue.select(i, step: step)
                            if option.advances {
                                player.cancel(clear: true)
                                reveal = false
                            } else {
                                reveal = true
                            }
                        }
                        .disabled(player.busy)
                        .accessibilityIdentifier("advanced.gap.pick.\(step).\(i)")
                    }
                } else {
                    Button(english ? "Show response choices" : "Mở các câu để chọn") { reveal = true }
                        .disabled(player.busy)
                        .accessibilityIdentifier("advanced.gap.show")
                }
            }
        }
    }
}
#endif
