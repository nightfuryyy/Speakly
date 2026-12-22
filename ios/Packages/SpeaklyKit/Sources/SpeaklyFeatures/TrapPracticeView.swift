#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

struct TrapPracticeView: View {
    let data: PronunciationCatalog
    let english: Bool
    let player: PronunciationPlayback
    @State private var query = ""
    @FocusState private var searching: Bool
    @State private var group = ""
    @State private var selectedID = ""
    @State private var part = PhrasePart.word

    var body: some View {
        let rows = data.matchingWords(query, group: group)
        let index = rows.firstIndex { $0.id == selectedID } ?? 0
        return PronunciationPage {
            PronunciationCard(english ? "Find a word" : "Tìm từ") {
                Text(english ? "\(rows.count) of \(data.words.count) words" : "\(rows.count) trong \(data.words.count) từ")
                    .foregroundStyle(SpeaklyWeb.muted)
                    .accessibilityIdentifier("words.count")
                TextField(english ? "Search by word or meaning" : "Tìm từ hoặc nghĩa", text: Binding(
                    get: { query }, set: { query = $0; select("") }
                ))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($searching)
                .submitLabel(.search)
                .onSubmit { searching = false }
                .padding(.horizontal, 10)
                .frame(minHeight: 44)
                .background(SpeaklyWeb.surfaceMuted, in: RoundedRectangle(cornerRadius: SpeaklyWeb.controlRadius, style: .continuous))
                .accessibilityIdentifier("words.search")

                let categories: [PronunciationOption<String>] = [
                    .init(id: "", title: english ? "All words" : "Tất cả"),
                    .init(id: "rhythm", title: english ? "Stress and rhythm" : "Nhịp và trọng âm"),
                    .init(id: "silent", title: english ? "Silent letters" : "Chữ câm"),
                    .init(id: "spelling", title: english ? "Unexpected spelling" : "Không đọc theo mặt chữ"),
                    .init(id: "endings", title: english ? "Ending sounds" : "Âm cuối"),
                    .init(id: "workplace", title: english ? "At work" : "Công việc"),
                ]
                PronunciationSelector(title: english ? "Category" : "Nhóm", current: group,
                                      summary: categories.first { $0.id == group }?.title ?? categories[0].title,
                                      groups: [.init(id: "groups", title: nil, rows: categories)],
                                      english: english, onOpen: pausePlayback) {
                    if group != $0 {
                        group = $0
                        select("")
                    }
                }
                .accessibilityIdentifier("words.category")
                if !query.isEmpty || !group.isEmpty {
                    Button(english ? "Reset filters" : "Xóa bộ lọc", systemImage: "arrow.counterclockwise") {
                        searching = false
                        query = ""
                        group = ""
                        select("")
                    }
                    .buttonStyle(PronunciationActionStyle())
                    .accessibilityIdentifier("words.reset")
                }
                if rows.indices.contains(index) {
                    let word = rows[index]
                    PronunciationSelector(title: english ? "Word \(index + 1)" : "Từ \(index + 1)", current: word.id,
                                          summary: word.word,
                                          groups: [.init(id: "words", title: nil, rows: rows.map {
                                              .init(id: $0.id, title: $0.word, detail: "/\($0.ipa)/")
                                          })], english: english, onOpen: pausePlayback) {
                        if word.id != $0 { select($0) }
                    }
                    .accessibilityIdentifier("words.choose")
                    if rows.count > 1 {
                        PronunciationPairLayout {
                            Button(english ? "Previous" : "Từ trước", systemImage: "chevron.backward") {
                                select(rows[(index + rows.count - 1) % rows.count].id)
                            }
                            .buttonStyle(PronunciationActionStyle())
                            Button(english ? "Next" : "Từ sau", systemImage: "chevron.forward") {
                                select(rows[(index + 1) % rows.count].id)
                            }
                            .buttonStyle(PronunciationActionStyle())
                        }
                    }
                }
                PronunciationPace(english: english, disabled: player.busy || player.state == .playback)
            }
            .disabled(player.busy)

            if rows.indices.contains(index) {
                let word = rows[index]
                let info = english ? word.en : word.vi
                sample(word, info)
                coaching(word, info)
            } else {
                PronunciationCard {
                    Label(english ? "No matching words" : "Không có từ phù hợp", systemImage: "magnifyingglass")
                        .font(.headline)
                        .accessibilityIdentifier("words.empty")
                }
            }
        }
        .navigationTitle(english ? "Tricky words" : "Từ dễ nhầm")
        .modifier(PracticeLifecycle(player: player))
    }

    private func pausePlayback() {
        searching = false
        if player.state == .playback { player.cancel() }
    }

    private func select(_ id: String) {
        if selectedID != id || id.isEmpty || part != .word { player.cancel(clear: true) }
        selectedID = id
        part = .word
    }

    @ViewBuilder
    private func sample(_ word: PronunciationCatalog.Trap, _ info: PronunciationCatalog.Explanation) -> some View {
        PronunciationCard {
            PublicLessonSourceLabel(online: data.downloadedIDs.contains(word.id), english: english)
            PronunciationGuideHeading(title: english ? "Say the word" : "Tạo âm", icon: "waveform")
            VStack(alignment: .leading, spacing: 6) {
                Text(word.word).font(.title.weight(.bold)).accessibilityIdentifier("words.word")
                Text("/\(word.ipa)/").font(.title3).foregroundStyle(SpeaklyWeb.accentDark)
                    .accessibilityIdentifier("words.ipa")
                Text(info.meaning).foregroundStyle(SpeaklyWeb.bodyText)
                Text(english ? "Stress syllable \(word.stress + 1): /\(word.syllables[word.stress])/"
                             : "Nhấn âm tiết \(word.stress + 1): /\(word.syllables[word.stress])/")
                    .font(.subheadline)
            }
            let parts: [PronunciationOption<PhrasePart>] = [
                .init(id: .word, title: english ? "Word" : "Từ"),
                .init(id: .phrase, title: english ? "Phrase" : "Cụm từ"),
                .init(id: .sentence, title: english ? "Sentence" : "Câu"),
            ]
            PronunciationSelector(title: english ? "Practice in a phrase or sentence" : "Ghép câu", current: part,
                                  summary: parts.first { $0.id == part }?.title ?? parts[0].title,
                                  groups: [.init(id: "examples", title: nil, rows: parts)],
                                  english: english, onOpen: pausePlayback) {
                if part != $0 { player.cancel(clear: true); part = $0 }
            }
            .disabled(player.busy)
            .accessibilityIdentifier("words.part")
            if part != .word || word.nounContext {
                if part == .word && word.nounContext {
                    Text(english ? "Listen in a phrase to hear the noun stress." : "Nghe trong cụm để nhận ra trọng âm danh từ.")
                        .font(.footnote)
                }
                Text(word.sample(part).text).font(.headline)
                if let meaning = part == .sentence ? info.sentence : info.phrase {
                    Text(meaning).foregroundStyle(SpeaklyWeb.muted)
                }
            }
            SelfComparison(english: english, player: player, sample: word.sample(part), seconds: part.limit)
        }
    }

    @ViewBuilder
    private func coaching(_ word: PronunciationCatalog.Trap, _ info: PronunciationCatalog.Explanation) -> some View {
        PronunciationCard {
            PronunciationGuideHeading(title: english ? "Hear and self-correct" : "Tự sửa", icon: "ear")
            Text(info.trap)
            if let cue = word.vi.reading {
                VStack(alignment: .leading, spacing: 8) {
                    CoachingStep(title: english ? "Possible misreading" : "Dễ đọc thành", text: cue.wrong)
                    CoachingStep(title: english ? "Closer Vietnamese cue" : "Gợi âm sát hơn", text: cue.closer)
                    Text(english ? "Vietnamese approximations, not an assessment of your voice."
                                 : "Chữ Việt chỉ gợi âm, không phải nhận xét bản thu của bạn.")
                        .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(english
                    ? "Possible misreading: \(cue.wrong). Closer Vietnamese cue: \(cue.closer). These are approximations."
                    : "Dễ đọc thành: \(cue.wrong). Gợi âm sát hơn: \(cue.closer). Đây chỉ là gợi âm.")
                .accessibilityIdentifier("words.reading")
                PronunciationGuideDisclosure(english ? "How to read the cues" : "Đọc ký hiệu thế nào?") {
                    ForEach(english ? data.reading.en : data.reading.vi, id: \.self) { Text($0) }
                }
            }
            CoachingStep(title: english ? "Try this" : "Cách luyện", text: info.fix)
            CoachingStep(title: english ? "Self-check" : "Tự kiểm tra", text: info.check)
            if let note = info.note, !note.isEmpty { Text(note).foregroundStyle(SpeaklyWeb.muted) }
            references(word)
        }
    }

    @ViewBuilder
    private func references(_ word: PronunciationCatalog.Trap) -> some View {
        PronunciationGuideDisclosure(english ? "Sources" : "Nguồn tham khảo") {
            Text(english ? word.evidence.noteEn : word.evidence.noteVi)
            PracticeReference(raw: word.source, english: english)
            if word.evidence.type != "reference" && word.evidence.url != word.source {
                PracticeReference(raw: word.evidence.url, english: english)
            }
        }
    }
}

struct PracticeReference: View {
    let raw: String
    let english: Bool
    var body: some View {
        if let url = URL(string: raw), url.scheme == "https", let host = url.host,
           url.user == nil, url.password == nil, url.port == nil {
            Link(destination: url) {
                Label((english ? "Open online: " : "Mở trên mạng: ") + host, systemImage: "arrow.up.right.square")
            }
        }
    }
}
#endif
