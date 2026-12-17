#if os(iOS)
import SpeaklyCore
import SwiftUI

struct ContrastPracticeView: View {
    let data: PronunciationCatalog
    let english: Bool
    let player: PronunciationPlayback
    @State private var pairIndex = 0
    @State private var roundIndex = 0
    @State private var side = 0
    @State private var part = 0
    @State private var session = ContrastSession(roundID: "", target: 0)
    @State private var attempts = 0
    @State private var correct = 0

    private var pair: PronunciationCatalog.Contrast { data.pairs[pairIndex] }
    private var round: PronunciationCatalog.Round { pair.rounds[roundIndex] }

    var body: some View {
        Form {
            Section(english ? "Listen for the difference" : "Nghe phân biệt") {
                Picker(english ? "Sound pair" : "Cặp âm", selection: Binding(
                    get: { pairIndex }, set: { start($0, 0) }
                )) {
                    ForEach(data.pairs.indices, id: \.self) { i in
                        let item = data.pairs[i]
                        Text("/" + item.phones.joined(separator: "/ · /") + "/  " +
                             item.rounds[0].words.joined(separator: " / ")).tag(i)
                    }
                }
                .pickerStyle(.navigationLink)
                Picker(english ? "Words" : "Cặp từ", selection: Binding(
                    get: { roundIndex }, set: { start(pairIndex, $0) }
                )) {
                    ForEach(pair.rounds.indices, id: \.self) { i in
                        Text(pair.rounds[i].words.joined(separator: " / ")).tag(i)
                    }
                }
            }
            .disabled(player.busy)
            quiz
            if let guide = data.guides[pair.phones[side]] {
                model(guide)
                coaching(english ? guide.en : guide.vi, voiced: guide.voiced)
            }
        }
        .navigationTitle(english ? "IPA • Sound pairs" : "Luyện IPA")
        .onAppear { if session.roundID.isEmpty { start(0, 0) } }
        .modifier(PracticeLifecycle(player: player))
    }

    private func start(_ p: Int, _ r: Int) {
        player.cancel(clear: true)
        pairIndex = p
        roundIndex = r
        part = 0
        side = 0
        session.start(roundID: data.pairs[p].rounds[r].id, target: .random(in: 0...1))
    }

    private func sample(_ i: Int) -> PronunciationSample {
        PronunciationSample(text: round.words[i], clip: round.clips?[i])
    }

    private var quiz: some View {
        Section(english ? "Which word did you hear?" : "Bạn nghe thấy từ nào?") {
            Button(english ? "Play mystery word" : "Nghe từ bí mật", systemImage: "ear") {
                let id = round.id
                player.play(sample(session.target)) { session.finishedPlayback(for: id) }
            }
            .accessibilityIdentifier("ipa.listen")
            ForEach(0..<2, id: \.self) { i in
                Button(round.words[i]) {
                    if let match = session.choose(i) {
                        attempts += 1
                        if match { correct += 1 }
                        player.cancel(clear: true)
                        side = session.target
                        part = 0
                    }
                }
                .disabled(!session.heard || session.chosen != nil)
                .accessibilityIdentifier("ipa.choice.\(i)")
            }
            if let chosen = session.chosen {
                let right = chosen == session.target
                let prefix = right ? (english ? "Correct: " : "Đúng: ") : (english ? "You heard: " : "Từ mẫu: ")
                HStack {
                    Image(systemName: right ? "checkmark.circle" : "ear").accessibilityHidden(true)
                    Text(verbatim: prefix + round.words[session.target])
                        .font(.headline)
                        .accessibilityIdentifier("ipa.result")
                }
                Text(english ? "\(correct)/\(attempts) correct this session" : "Nghe đúng \(correct)/\(attempts) lượt")
            }
            if player.error != nil { VoiceNotice(english: english, player: player) }
            Button(english ? "Next pair of words" : "Cặp từ tiếp theo") {
                let next = (roundIndex + 1) % pair.rounds.count
                start(next == 0 ? (pairIndex + 1) % data.pairs.count : pairIndex, next)
            }
            .accessibilityIdentifier("ipa.next")
            if let id = session.missed.first {
                Button(english ? "Retry missed pairs (\(session.missed.count))" : "Ôn cặp còn nhầm (\(session.missed.count))") {
                    for (p, item) in data.pairs.enumerated() {
                        if let r = item.rounds.firstIndex(where: { $0.id == id }) {
                            start(p, r)
                            return
                        }
                    }
                }
            }
        }
        .disabled(player.busy)
    }

    @ViewBuilder
    private func model(_ guide: PronunciationCatalog.Guide) -> some View {
        Section(english ? "Practice one sound" : "Luyện từng âm") {
            Picker(english ? "Sound" : "Âm", selection: Binding(
                get: { side }, set: { player.cancel(clear: true); side = $0; part = 0 }
            )) {
                ForEach(0..<2, id: \.self) { i in
                    Text("\(round.words[i]) /\(round.before)\(pair.phones[i])\(round.after)/").tag(i)
                }
            }
            .disabled(player.busy)
            Picker(english ? "Practice" : "Mẫu luyện", selection: Binding(
                get: { part }, set: { player.cancel(clear: true); part = $0 }
            )) {
                Text(round.words[side]).tag(0)
                if round.words[side] != guide.word { Text(guide.word).tag(1) }
                Text(english ? "Phrase" : "Cụm từ").tag(2)
                Text(english ? "Sentence" : "Câu").tag(3)
            }
            .disabled(player.busy)
            let selected = modelSample(guide)
            Text(selected.text).font(.title3.weight(.semibold))
            if !english && part >= 2 { Text(part == 2 ? guide.phraseVi : guide.sentenceVi).foregroundStyle(.secondary) }
            SelfComparison(english: english, player: player, sample: selected, seconds: part == 3 ? 12 : 6)
        }
    }

    private func modelSample(_ guide: PronunciationCatalog.Guide) -> PronunciationSample {
        switch part {
        case 1: PronunciationSample(text: guide.word, clip: guide.clip)
        case 2: PronunciationSample(text: guide.phrase)
        case 3: PronunciationSample(text: guide.sentence)
        default: sample(side)
        }
    }

    @ViewBuilder
    private func coaching(_ coach: PronunciationCatalog.Coaching, voiced: Bool) -> some View {
        Section("/\(pair.phones[side])/ · \(coach.name)") {
            Label(voiced ? (english ? "Voiced" : "Hữu thanh") : (english ? "Voiceless" : "Vô thanh"),
                  systemImage: voiced ? "waveform" : "wind")
            Text(coach.bridge).accessibilityIdentifier("ipa.bridge")
            CoachingStep(title: english ? "Lips and jaw" : "Môi và hàm", text: coach.mouth)
            CoachingStep(title: english ? "Tongue" : "Lưỡi", text: coach.tongue)
            CoachingStep(title: english ? "Air and voice" : "Hơi và giọng", text: coach.air)
            CoachingStep(title: english ? "Put it together" : "Ghép âm", text: coach.cue)
            CoachingStep(title: english ? "Watch for" : "Chú ý", text: coach.mistake)
            CoachingStep(title: english ? "Self-check" : "Tự kiểm tra", text: coach.check)
        }
    }
}

struct CoachingStep: View {
    let title: String
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold))
            Text(text)
        }
        .accessibilityElement(children: .combine)
    }
}
#endif
