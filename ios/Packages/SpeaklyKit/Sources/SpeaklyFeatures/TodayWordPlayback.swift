import Foundation

/// Keep the lesson's visible punctuation intact; send only the bounded English word to local speech.
nonisolated struct PracticeWordToken: Equatable, Sendable {
    let display: String
    let spoken: String?

    static func inSentence(_ sentence: String) -> [Self] {
        sentence.split(whereSeparator: \.isWhitespace).map { value in
            let display = String(value)
            let text = display.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
            let isWord = text.utf8.count <= 80
                && text.range(of: #"^[A-Za-z]+(?:['’‐‑-][A-Za-z]+)*$"#, options: .regularExpression) != nil
            return Self(display: display, spoken: isWord ? text : nil)
        }
    }
}

#if os(iOS)
import SwiftUI

/// Preserve the website's centered, short line breaks without reducing 44pt word hit targets.
struct PracticeWordFlow: Layout {
    let lineWidth: CGFloat?
    var leading = false
    private var gap: CGFloat { 3 }

    private func rows(_ width: CGFloat, _ subviews: Subviews) -> [[(Int, CGSize)]] {
        var rows: [[(Int, CGSize)]] = []
        var current: [(Int, CGSize)] = []
        var rowWidth: CGFloat = 0
        for (index, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.init(width: width, height: nil))
            let needed = size.width + (current.isEmpty ? 0 : gap)
            if rowWidth + needed > width, !current.isEmpty {
                rows.append(current)
                current = []
                rowWidth = 0
            }
            rowWidth += size.width + (current.isEmpty ? 0 : gap)
            current.append((index, size))
        }
        if !current.isEmpty { rows.append(current) }
        return rows
    }

    private func width(_ input: CGFloat?) -> CGFloat {
        let value = input ?? lineWidth ?? 360
        return max(1, min(value.isFinite ? value : 360, lineWidth ?? .greatestFiniteMagnitude))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = width(proposal.width)
        let rows = rows(width, subviews)
        return CGSize(width: width, height: rows.reduce(0) { $0 + ($1.map { $0.1.height }.max() ?? 0) })
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(width(bounds.width), subviews) {
            let width = row.reduce(0) { $0 + $1.1.width } + gap * CGFloat(max(0, row.count - 1))
            let height = row.map { $0.1.height }.max() ?? 0
            var x = leading ? bounds.minX : bounds.midX - width / 2
            for (index, size) in row {
                subviews[index].place(at: CGPoint(x: x, y: y + (height - size.height) / 2), anchor: .topLeading,
                                      proposal: .init(size))
                x += size.width + gap
            }
            y += height
        }
    }
}
#endif
