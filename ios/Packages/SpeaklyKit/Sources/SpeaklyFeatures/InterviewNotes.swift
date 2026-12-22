#if os(iOS)
import CoreTransferable
import Foundation
import SpeaklyCore
import SwiftUI
import UniformTypeIdentifiers

private nonisolated struct InterviewTextExport: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .plainText) { $0.data }
    }
}

/// Only export at the user's request through the system Files sheet. Do not
/// create a public link, temporary document cache or default destination.
struct InterviewNotes: View {
    let run: InterviewRun
    let english: Bool
    @State private var export: InterviewTextExport?
    @State private var presented = false
    @State private var failed = false

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        let notes = run.shareableNotes(english: english)
        VStack(alignment: .leading, spacing: 8) {
            Text(t("Ghi chú gồm câu hỏi, câu bạn đã gõ và nhận xét nếu có. Không kèm hồ sơ hay bản ghi. Kiểm tra nội dung trước khi chia sẻ.",
                   "Notes include questions, your typed answers and feedback, if any. No profile or audio. Review the text before sharing."))
                .font(.footnote)
            Button {
                failed = false
                export = InterviewTextExport(data: Data(notes.utf8))
                presented = true
            } label: {
                Label(t("Lưu tệp TXT", "Save TXT file"), systemImage: "doc.text")
                    .frame(minHeight: 44)
            }
            .accessibilityIdentifier("interview.export")
            ShareLink(item: notes) {
                Label(t("Chia sẻ ghi chú", "Share notes"), systemImage: "square.and.arrow.up")
                    .frame(minHeight: 44).contentShape(Rectangle())
            }
            if failed {
                Text(t("Chưa thể lưu. Ghi chú vẫn ở đây để bạn thử lại.",
                       "Could not save. Your notes are still here to try again."))
            }
        }
        .fileExporter(isPresented: $presented, item: export, contentTypes: [.plainText],
                      defaultFilename: "Speakly-Interview.txt", onCompletion: { result in
            if case .failure = result { failed = true }
            export = nil
        }, onCancellation: { export = nil })
    }
}

struct InterviewSTAR: View {
    let english: Bool
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        DisclosureGroup(t("Kể một trải nghiệm theo STAR", "Tell a story with STAR")) {
            VStack(alignment: .leading, spacing: 10) {
                Text(t("S • Tình huống: Chuyện gì đã xảy ra?", "S • Situation: What happened?"))
                Text("Our checkout was slow on mobile.")
                Text(t("T • Nhiệm vụ: Bạn chịu trách nhiệm gì?", "T • Task: What were you responsible for?"))
                Text("I needed to find the cause.")
                Text(t("A • Hành động: Chính bạn đã làm gì?", "A • Action: What did you do yourself?"))
                Text("I traced the requests and removed a duplicate call.")
                Text(t("R • Kết quả: Điều gì thay đổi?", "R • Result: What changed?"))
                Text("The checkout loaded faster in our next test.")
                Text(t("Chỉ dùng số liệu bạn biết chắc. Không cần áp dụng STAR cho mọi câu hỏi.",
                       "Use numbers only if you know them. Not every answer needs STAR."))
                    .font(.footnote)
            }
            .padding(.vertical, 8)
        }
        .accessibilityIdentifier("interview.star")
        .frame(minHeight: 44)
    }
}
#endif
