#if os(iOS)
import SpeaklyCore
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
        Form {
            Section(english ? "\(rows.count) of \(data.words.count) words" : "\(rows.count) trong \(data.words.count) từ") {
                TextField(english ? "Search by word or meaning" : "Tìm từ hoặc nghĩa", text: Binding(
                    get: { query }, set: { query = $0; select("") }
                ))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($searching)
                .submitLabel(.search)
                .onSubmit { searching = false }
                .accessibilityIdentifier("words.search")
                Picker(english ? "Category" : "Nhóm", selection: Binding(
                    get: { group }, set: { group = $0; select("") }
                )) {
                    Text(english ? "All words" : "Tất cả").tag("")
                    Text(english ? "Stress and rhythm" : "Nhịp và trọng âm").tag("rhythm")
                    Text(english ? "Silent letters" : "Chữ câm").tag("silent")
                    Text(english ? "Unexpected spelling" : "Không đọc theo mặt chữ").tag("spelling")
                    Text(english ? "Ending sounds" : "Âm cuối").tag("endings")
                    Text(english ? "At work" : "Công việc").tag("workplace")
                }
                if !query.isEmpty || !group.isEmpty {
                    Button(english ? "Reset filters" : "Xóa bộ lọc") {
                        searching = false
                        query = ""
                        group = ""
                        select("")
                    }
                    .accessibilityIdentifier("words.reset")
                }
            }
            .disabled(player.busy)

            if rows.indices.contains(index) {
                let word = rows[index]
                let info = english ? word.en : word.vi
                Section {
                    Picker(english ? "Word \(index + 1)" : "Từ \(index + 1)", selection: Binding(
                        get: { word.id }, set: { select($0) }
                    )) {
                        ForEach(rows) { item in Text(item.word).tag(item.id) }
                    }
                    .pickerStyle(.navigationLink)
                    if rows.count > 1 {
                        HStack {
                            Button(english ? "Previous" : "Từ trước", systemImage: "chevron.backward") {
                                select(rows[(index + rows.count - 1) % rows.count].id)
                            }
                            Spacer()
                            Button(english ? "Next" : "Từ sau", systemImage: "chevron.forward") {
                                select(rows[(index + 1) % rows.count].id)
                            }
                        }
                        .buttonStyle(.borderless)
                    }
                }
                .disabled(player.busy)
                sample(word, info)
                coaching(word, info)
                references(word)
            } else {
                HStack {
                    Image(systemName: "magnifyingglass").accessibilityHidden(true)
                    Text(english ? "No matching words" : "Không có từ phù hợp")
                        .font(.headline)
                        .accessibilityIdentifier("words.empty")
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(english ? "Tricky words" : "Từ dễ nhầm")
        .modifier(PracticeLifecycle(player: player))
    }

    private func select(_ id: String) {
        if selectedID != id || id.isEmpty || part != .word { player.cancel(clear: true) }
        selectedID = id
        part = .word
    }

    @ViewBuilder
    private func sample(_ word: PronunciationCatalog.Trap, _ info: PronunciationCatalog.Explanation) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text(word.word).font(.title.weight(.bold)).accessibilityIdentifier("words.word")
                Text("/\(word.ipa)/").font(.title3).accessibilityIdentifier("words.ipa")
                Text(info.meaning).foregroundStyle(.secondary)
                Text(english ? "Stress syllable \(word.stress + 1): /\(word.syllables[word.stress])/"
                             : "Nhấn âm tiết \(word.stress + 1): /\(word.syllables[word.stress])/")
                    .font(.subheadline)
            }
            Picker(english ? "Practice" : "Mẫu luyện", selection: Binding(
                get: { part }, set: { if part != $0 { player.cancel(clear: true); part = $0 } }
            )) {
                Text(english ? "Word" : "Từ").tag(PhrasePart.word)
                Text(english ? "Phrase" : "Cụm từ").tag(PhrasePart.phrase)
                Text(english ? "Sentence" : "Câu").tag(PhrasePart.sentence)
            }
            .disabled(player.busy)
            if part != .word || word.nounContext {
                if part == .word && word.nounContext {
                    Text(english ? "Listen in a phrase to hear the noun stress." : "Nghe trong cụm để nhận ra trọng âm danh từ.")
                        .font(.footnote)
                }
                Text(word.sample(part).text).font(.headline)
                if let meaning = part == .sentence ? info.sentence : info.phrase {
                    Text(meaning).foregroundStyle(.secondary)
                }
            }
            SelfComparison(english: english, player: player, sample: word.sample(part), seconds: part.limit)
        }
    }

    @ViewBuilder
    private func coaching(_ word: PronunciationCatalog.Trap, _ info: PronunciationCatalog.Explanation) -> some View {
        Section(english ? "What to listen for" : "Chỗ dễ đọc nhầm") {
            Text(info.trap)
            if let cue = word.vi.reading {
                VStack(alignment: .leading, spacing: 8) {
                    CoachingStep(title: english ? "Possible misreading" : "Dễ đọc thành", text: cue.wrong)
                    CoachingStep(title: english ? "Closer Vietnamese cue" : "Gợi âm sát hơn", text: cue.closer)
                    Text(english ? "Vietnamese approximations, not an assessment of your voice."
                                 : "Chữ Việt chỉ gợi âm, không phải nhận xét bản thu của bạn.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(english
                    ? "Possible misreading: \(cue.wrong). Closer Vietnamese cue: \(cue.closer). These are approximations."
                    : "Dễ đọc thành: \(cue.wrong). Gợi âm sát hơn: \(cue.closer). Đây chỉ là gợi âm.")
                .accessibilityIdentifier("words.reading")
                DisclosureGroup(english ? "How to read the cues" : "Đọc ký hiệu thế nào?") {
                    ForEach(english ? data.reading.en : data.reading.vi, id: \.self) { Text($0) }
                }
            }
            CoachingStep(title: english ? "Try this" : "Cách luyện", text: info.fix)
            CoachingStep(title: english ? "Self-check" : "Tự kiểm tra", text: info.check)
            if let note = info.note, !note.isEmpty { Text(note).foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder
    private func references(_ word: PronunciationCatalog.Trap) -> some View {
        Section {
            DisclosureGroup(english ? "Sources" : "Nguồn tham khảo") {
                Text(english ? word.evidence.noteEn : word.evidence.noteVi)
                PracticeReference(raw: word.source, english: english)
                if word.evidence.type != "reference" && word.evidence.url != word.source {
                    PracticeReference(raw: word.evidence.url, english: english)
                }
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
