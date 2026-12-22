#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// A percentage alone sends learners hunting. Name each word to fix, wherever dictation is checked.
public struct DictationCorrections: View {
    private let result: MediaDictation
    private let english: Bool
    private let identifier: String
    @State private var showAll = false
    private static let first = 12

    public init(_ result: MediaDictation, english: Bool, identifier: String) {
        self.result = result
        self.english = english
        self.identifier = identifier
    }

    public var body: some View {
        let edits = result.corrections
        if edits.isEmpty {
            Label(english ? "Every word matches." : "Đúng tất cả các từ.", systemImage: "checkmark.circle")
                .foregroundStyle(SpeaklyWeb.emerald)
                .accessibilityIdentifier(identifier)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text(english ? "Words to fix" : "Từ cần sửa").font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier(identifier)
                ForEach(0..<(showAll ? edits.count : min(Self.first, edits.count)), id: \.self) { index in
                    Text(verbatim: Self.text(edits[index], english: english)).privacySensitive()
                }
                if edits.count > Self.first {
                    Button(showAll ? (english ? "Show fewer" : "Thu gọn")
                                   : (english ? "Show all \(edits.count)" : "Xem tất cả \(edits.count) chỗ")) {
                        showAll.toggle()
                    }
                    .buttonStyle(SpeaklyLinkButtonStyle())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    static func text(_ edit: MediaDictation.Edit, english: Bool) -> String {
        switch edit.kind {
        case .correct: ""
        case .extra: (english ? "Extra: " : "Thừa: ") + (edit.actual ?? "")
        case .missing: (english ? "Missing: " : "Thiếu: ") + (edit.expected ?? "")
        case .wrong: (edit.actual ?? "") + " → " + (edit.expected ?? "")
        }
    }
}
#endif
