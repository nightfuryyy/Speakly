#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

struct ContrastPracticeView: View {
    private enum Mode { case listen, repeatSound }

    let data: PronunciationCatalog
    let english: Bool
    let player: PronunciationPlayback
    @Environment(ReviewModel.self) private var review: ReviewModel?
    @State private var mode: Mode = .listen
    @State private var pairIndex = 0
    @State private var roundIndex = 0
    @State private var side = 0
    @State private var part = 0
    @State private var session = ContrastSession(roundID: "", target: 0)
    @State private var attempts = 0
    @State private var correct = 0

    private var pair: PronunciationCatalog.Contrast { data.pairs[pairIndex] }
    private var round: PronunciationCatalog.Round { pair.rounds[roundIndex] }
    private var pace: SamplePace { review?.page?.pace ?? .normal }

    var body: some View {
        PronunciationPage {
            chooser
            examples
            if mode == .listen {
                quiz
            } else if let guide = data.guides[pair.phones[side]] {
                model(guide)
                coaching(english ? guide.en : guide.vi, voiced: guide.voiced)
            }
        }
        .navigationTitle(english ? "IPA · Sound pairs" : "Luyện IPA")
        .onAppear { if session.roundID.isEmpty { start(0, 0) } }
        .modifier(PracticeLifecycle(player: player))
    }

    private func caption(_ item: PronunciationCatalog.Contrast) -> String {
        "/" + item.phones.joined(separator: "/ · /") + "/"
    }

    private var groups: [PronunciationOptionGroup<Int>] {
        let groups = [
            ("vowel", english ? "Vowels" : "Nguyên âm đơn"),
            ("glide", english ? "Diphthongs" : "Nguyên âm đôi"),
            ("consonant", english ? "Consonants" : "Phụ âm"),
        ]
        var result: [PronunciationOptionGroup<Int>] = groups.map { group in
            let rows: [PronunciationOption<Int>] = data.pairs.indices.compactMap { index in
                let item = data.pairs[index]
                guard item.group == group.0 else { return nil }
                return PronunciationOption(id: index, title: caption(item), detail: item.rounds[0].words.joined(separator: " / "))
            }
            return PronunciationOptionGroup(id: group.0, title: group.1, rows: rows)
        }
        // Keep a new catalog group reachable rather than hiding unknown entries.
        let known = Set(groups.map { $0.0 })
        let other = data.pairs.indices.filter { !known.contains(data.pairs[$0].group) }
        if !other.isEmpty {
            result.append(PronunciationOptionGroup(id: "other", title: english ? "Other sounds" : "Âm khác",
                rows: other.map { PronunciationOption(id: $0, title: caption(data.pairs[$0])) }))
        }
        return result.filter { !$0.rows.isEmpty }
    }

    private var chooser: some View {
        PronunciationCard(english ? "Choose a contrast" : "Chọn cặp âm") {
            SpeaklyEyebrow("General American")
            PronunciationSelector(title: english ? "Sound pair" : "Cặp âm", current: pairIndex, summary: caption(pair),
                                  groups: groups, english: english, onOpen: pausePlayback) {
                if pairIndex != $0 { start($0, 0) }
            }
            .accessibilityIdentifier("ipa.pairs")
            PronunciationSelector(title: english ? "Word pair \(roundIndex + 1)/\(pair.rounds.count)"
                                                 : "Cặp từ \(roundIndex + 1)/\(pair.rounds.count)",
                                  current: roundIndex, summary: round.words.joined(separator: " / "),
                                  groups: [.init(id: "rounds", title: nil, rows: pair.rounds.indices.map {
                                      .init(id: $0, title: pair.rounds[$0].words.joined(separator: " / "))
                                  })], english: english, onOpen: pausePlayback) {
                if roundIndex != $0 { start(pairIndex, $0) }
            }
            .accessibilityIdentifier("ipa.rounds")
            PronunciationPace(english: english, disabled: player.busy || player.state == .playback)
        }
        .disabled(player.busy)
    }

    private var examples: some View {
        PronunciationCard(english ? "Hear the two sounds" : "Nghe hai âm mẫu") {
            PronunciationPairLayout {
                ForEach(0..<2, id: \.self) { i in
                    Button {
                        if side != i {
                            player.cancel(clear: true)
                            side = i
                            part = 0
                        }
                        player.play(sample(i), pace: pace, at: .example)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Label(round.words[i], systemImage: "speaker.wave.2")
                                .font(.headline)
                            Text(verbatim: phonetic(i)).font(.body)
                            PronunciationSourceNote(source: player.source(for: sample(i)), english: english)
                        }
                    }
                    .buttonStyle(PronunciationActionStyle(selected: side == i))
                    .accessibilityAddTraits(side == i ? .isSelected : [])
                    .accessibilityIdentifier("ipa.example.\(i)")
                    .disabled(player.busy)
                }
            }
            PronunciationStatus(english: english, player: player, location: .example)
            PronunciationPairLayout {
                modeButton(.listen, english ? "Listen for the difference" : "Nghe phân biệt",
                           icon: "headphones", id: "ipa.mode.listen")
                modeButton(.repeatSound, english ? "Repeat" : "Nói theo", icon: "mic", id: "ipa.mode.repeat")
            }
        }
    }

    private func modeButton(_ item: Mode, _ title: String, icon: String, id: String) -> some View {
        Button {
            guard mode != item else { return }
            player.cancel() // A same-target recording may still be replayed when you return.
            mode = item
        } label: {
            Label(title, systemImage: mode == item ? "checkmark.circle.fill" : icon)
        }
        .buttonStyle(PronunciationActionStyle(primary: mode == item))
        .accessibilityAddTraits(mode == item ? .isSelected : [])
        .accessibilityIdentifier(id)
        .disabled(player.busy)
    }

    private func pausePlayback() {
        if player.state == .playback { player.cancel() }
    }

    private func start(_ p: Int, _ r: Int) {
        player.cancel(clear: true)
        pairIndex = p
        roundIndex = r
        part = 0
        side = 0
        mode = .listen
        session.start(roundID: data.pairs[p].rounds[r].id, target: .random(in: 0...1))
    }

    private func selectQuizWord() {
        let target = session.target
        player.cancel(clear: side != target || part != 0)
        side = target
        part = 0
    }

    private func sample(_ i: Int) -> PronunciationSample {
        PronunciationSample(text: round.words[i], clip: round.clips?[i])
    }

    private func phonetic(_ i: Int) -> String {
        "/\(round.before)\(pair.phones[i])\(round.after)/"
    }

    private var quiz: some View {
        PronunciationCard(english ? "Which word did you hear?" : "Bạn nghe thấy từ nào?") {
            Button(english ? "Play mystery word" : "Nghe từ bí mật", systemImage: "ear") {
                let id = round.id
                player.play(sample(session.target), pace: pace, at: .quiz) { session.finishedPlayback(for: id) }
            }
            .buttonStyle(PronunciationActionStyle(primary: !session.heard))
            .accessibilityIdentifier("ipa.listen")
            PronunciationStatus(english: english, player: player, location: .quiz)
            PronunciationPairLayout {
                ForEach(0..<2, id: \.self) { i in
                    Button(round.words[i]) {
                        if let match = session.choose(i) {
                            attempts += 1
                            if match { correct += 1 }
                            selectQuizWord()
                        }
                    }
                    .buttonStyle(PronunciationActionStyle())
                    .disabled(!session.heard || session.chosen != nil || player.state == .playback)
                    .accessibilityIdentifier("ipa.choice.\(i)")
                }
            }
            if let chosen = session.chosen {
                let right = chosen == session.target
                let prefix = right ? (english ? "Correct: " : "Đúng: ") : (english ? "You heard: " : "Từ mẫu: ")
                HStack {
                    Image(systemName: right ? "checkmark.circle" : "ear").accessibilityHidden(true)
                    Text(verbatim: prefix + round.words[session.target]).font(.headline)
                        .accessibilityIdentifier("ipa.result")
                }
                .foregroundStyle(right ? SpeaklyWeb.emerald : SpeaklyWeb.ink)
                Text(english ? "\(correct)/\(attempts) correct this session" : "Nghe đúng \(correct)/\(attempts) lượt")
                    .foregroundStyle(SpeaklyWeb.muted)
                Button(english ? "Repeat this word" : "Nói theo từ này", systemImage: "mic") {
                    selectQuizWord()
                    mode = .repeatSound
                }
                .buttonStyle(PronunciationActionStyle())
            }
            Button(english ? "Next pair of words" : "Cặp từ tiếp theo", systemImage: "arrow.right") {
                let next = (roundIndex + 1) % pair.rounds.count
                start(next == 0 ? (pairIndex + 1) % data.pairs.count : pairIndex, next)
            }
            .buttonStyle(PronunciationActionStyle())
            .accessibilityIdentifier("ipa.next")
            if let id = session.missed.first {
                Button(english ? "Retry missed pairs (\(session.missed.count))" : "Ôn cặp còn nhầm (\(session.missed.count))",
                       systemImage: "arrow.counterclockwise") {
                    for (p, item) in data.pairs.enumerated() {
                        if let r = item.rounds.firstIndex(where: { $0.id == id }) {
                            start(p, r)
                            return
                        }
                    }
                }
                .buttonStyle(PronunciationActionStyle())
                .accessibilityIdentifier("ipa.reviewMissed")
            }
        }
        .disabled(player.busy)
    }

    private func model(_ guide: PronunciationCatalog.Guide) -> some View {
        let selected = modelSample(guide)
        return PronunciationCard(english ? "Practice one sound" : "Luyện từng âm") {
            let options: [PronunciationOption<Int>] = [
                .init(id: 0, title: round.words[side]),
                .init(id: 1, title: guide.word),
                .init(id: 2, title: english ? "Phrase" : "Cụm từ"),
                .init(id: 3, title: english ? "Sentence" : "Câu"),
            ]
            PronunciationSelector(title: english ? "Practice example" : "Mẫu luyện", current: part,
                                  summary: options[part].title,
                                  groups: [.init(id: "example", title: nil, rows: options.filter {
                                      $0.id != 1 || guide.word != round.words[side]
                                  })], english: english, onOpen: pausePlayback) {
                if part != $0 {
                    player.cancel(clear: true)
                    part = $0
                }
            }
            .disabled(player.busy)
            .accessibilityIdentifier("ipa.part")
            Text(verbatim: selected.text).font(.title3.weight(.semibold))
            if !english && part >= 2 { Text(part == 2 ? guide.phraseVi : guide.sentenceVi).foregroundStyle(SpeaklyWeb.muted) }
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

    private func coaching(_ coach: PronunciationCatalog.Coaching, voiced: Bool) -> some View {
        PronunciationCard("/\(pair.phones[side])/ · \(coach.name)") {
            Label(voiced ? (english ? "Voiced" : "Hữu thanh") : (english ? "Voiceless" : "Vô thanh"),
                  systemImage: voiced ? "waveform" : "wind")
                .foregroundStyle(SpeaklyWeb.accentDark)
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
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}
#endif
