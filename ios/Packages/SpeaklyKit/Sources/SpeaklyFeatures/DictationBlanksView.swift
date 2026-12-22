#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// Fill the gaps by tapping words, so the keyboard never covers the line being learned.
struct DictationBlanksView: View {
    let exercise: DictationBlanks
    let english: Bool
    /// Blank index to choice index. Owned by the screen, so switching to typing keeps it.
    @Binding var filled: [Int: Int]
    @State private var target: Int?
    @State private var wrong: Set<Int>?

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }
    private var next: Int? { target ?? exercise.answers.indices.first { filled[$0] == nil } }
    private var complete: Bool { filled.count == exercise.answers.count }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(exercise.lines.indices, id: \.self) { row in
                    PracticeWordFlow(lineWidth: nil, leading: true) {
                        ForEach(exercise.lines[row].indices, id: \.self) { column in
                            piece(exercise.lines[row][column])
                        }
                    }
                }
            }
            Text(complete ? t("Chạm vào một ô để đổi từ.", "Tap a gap to change its word.")
                          : t("Nghe rồi chạm từ để điền vào ô đang chọn.", "Listen, then tap a word to fill the selected gap."))
                .font(.footnote).foregroundStyle(SpeaklyWeb.muted)
            PracticeWordFlow(lineWidth: nil, leading: true) {
                ForEach(exercise.choices, id: \.self) { choice(at: $0) }
            }
            HStack(spacing: 10) {
                Button(t("Kiểm tra", "Check")) { check() }
                    .buttonStyle(SpeaklyPrimaryButtonStyle())
                    .disabled(!complete || wrong != nil)
                    .accessibilityIdentifier("dictation.blanks.check")
                if !filled.isEmpty {
                    Button(t("Xóa các ô", "Clear gaps")) { filled = [:]; target = nil; wrong = nil }
                        .buttonStyle(SpeaklySecondaryButtonStyle())
                        .accessibilityIdentifier("dictation.blanks.reset")
                }
            }
            Text(t("Luyện nhanh, không tính điểm và không xóa lỗi cần ôn.", "Quick practice: no score, and mistakes stay in your review list."))
                .font(.caption).foregroundStyle(SpeaklyWeb.muted)
            if let wrong {
                Text(result(wrong)).font(.headline)
                    .foregroundStyle(wrong.isEmpty ? SpeaklyWeb.emerald : SpeaklyWeb.accentDark)
                    .accessibilityIdentifier("dictation.blanks.result")
            }
        }
        .sensoryFeedback(trigger: wrong) { _, new in new.map { $0.isEmpty ? .success : .warning } }
    }

    @ViewBuilder private func piece(_ piece: DictationBlanks.Piece) -> some View {
        switch piece {
        case .word(let word):
            Text(verbatim: word).font(SpeaklyWeb.readingFont).foregroundStyle(SpeaklyWeb.ink)
                .padding(.horizontal, 2).frame(minHeight: 44)
        case .blank(let index, let before, let after):
            // One layout item, so a comma never wraps away from its gap.
            HStack(spacing: 1) {
                if !before.isEmpty { Text(verbatim: before) }
                gap(index)
                if !after.isEmpty { Text(verbatim: after) }
            }
            .font(SpeaklyWeb.readingFont).foregroundStyle(SpeaklyWeb.ink)
        }
    }

    private func gap(_ index: Int) -> some View {
        let word = filled[index].flatMap { exercise.answers.indices.contains($0) ? exercise.answers[$0] : nil }
        let missed = wrong?.contains(index) == true
        let right = wrong != nil && !missed
        let color = missed ? SpeaklyWeb.danger : right ? SpeaklyWeb.emerald : SpeaklyWeb.accentDark
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return Button {
            filled[index] = nil
            target = index
            wrong = nil
        } label: {
            HStack(spacing: 3) {
                Text(verbatim: word ?? String(index + 1))
                    .font(word == nil ? .footnote : SpeaklyWeb.readingFont)
                // Not by colour alone.
                if missed { Image(systemName: "xmark").font(.caption2.weight(.bold)) }
                if right { Image(systemName: "checkmark").font(.caption2.weight(.bold)) }
            }
            .foregroundStyle(color)
            .padding(.horizontal, 8).frame(minWidth: 56, minHeight: 34)
            .background(missed ? SpeaklyWeb.dangerSoft : right ? SpeaklyWeb.emeraldSoft : SpeaklyWeb.accentSoft, in: shape)
            .overlay { shape.strokeBorder(color, lineWidth: next == index && wrong == nil ? 2 : 0.5) }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t("Ô \(index + 1)", "Gap \(index + 1)"))
        .accessibilityValue((word ?? t("trống", "empty")) + (missed ? t(", chưa đúng", ", not right") : right ? t(", đúng", ", correct") : ""))
        .accessibilityAddTraits(next == index ? .isSelected : [])
        .accessibilityIdentifier("dictation.blanks.gap.\(index)")
    }

    private func choice(at index: Int) -> some View {
        let used = filled.values.contains(index)
        return Button {
            guard let next else { return }
            filled[next] = index
            target = nil
            wrong = nil
        } label: {
            Text(verbatim: exercise.answers[index]).padding(.horizontal, 2)
        }
        .buttonStyle(SpeaklySecondaryButtonStyle())
        .disabled(used || next == nil)
        .accessibilityIdentifier("dictation.blanks.choice.\(index)")
    }

    private func check() {
        let mistakes = exercise.mistakes(filled)
        wrong = mistakes
        announceResult(result(mistakes))
    }

    private func result(_ wrong: Set<Int>) -> String {
        let count = exercise.answers.count
        return wrong.isEmpty ? t("Đúng cả \(count) từ.", "All \(count) words right.")
            : t("Đúng \(count - wrong.count)/\(count). Nghe lại các ô có dấu ✕.",
                "\(count - wrong.count)/\(count) right. Listen again for the gaps marked ✕.")
    }
}
#endif
