#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

public struct MediaShelfBrowser: View {
    public let english: Bool
    public let youtube: Bool
    public let revision: Int
    public let open: (MediaShelfSource, MediaShelfPosition) -> Void
    @State private var rows: [MediaShelfSource] = []
    @State private var query = ""
    @State private var expanded = false
    @State private var failed = false
    @State private var pendingDelete: UUID?
    @State private var confirmDelete = false

    public init(english: Bool, youtube: Bool, revision: Int, open: @escaping (MediaShelfSource, MediaShelfPosition) -> Void) {
        self.english = english; self.youtube = youtube; self.revision = revision; self.open = open
    }

    private func refresh() async {
        do {
            let records = try await MediaShelf.shared.all()
            try Task.checkCancellation()
            rows = records.filter { ($0.videoID != nil) == youtube }
            if rows.isEmpty { expanded = false; query = "" }
            failed = false
        } catch is CancellationError {} catch { failed = true }
    }

    private var shelfStatus: String {
        let count = rows.count
        if english {
            let sources = count == 1 ? "1 source" : "\(count) sources"
            return sources + (expanded ? ", expanded" : ", collapsed")
        }
        return "\(count) nguồn" + (expanded ? ", đã mở" : ", đã thu")
    }

    @ViewBuilder private var entries: some View {
        TextField(english ? "Find a title or line" : "Tìm tên hoặc lời thoại", text: $query)
            .speaklyInput().privacySensitive().accessibilityIdentifier("media.shelf.query")
        ForEach(rows) { source in
            let hits = source.positions(query)
            if !hits.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(verbatim: source.title).font(.headline).privacySensitive()
                    ForEach(hits, id: \.self) { position in
                        let index = position.line
                        Button { open(source, position) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(index + 1) · \(source.lines[index].text)")
                                    .lineLimit(2).privacySensitive()
                                if position.resumeSelection, let end = source.sceneEnd {
                                    Text((english ? "Resume scene · Lines " : "Mở lại cảnh · Câu ") + String(index + 1) + "–" + String(end))
                                        .font(.caption)
                                }
                            }
                        }
                        .buttonStyle(SpeaklyLinkButtonStyle())
                        .accessibilityIdentifier("media.shelf.line." + position.sourceID.uuidString
                            + (position.resumeSelection ? ".scene." : ".") + String(index))
                    }
                    Button(english ? "Remove saved source" : "Xóa nguồn đã lưu", role: .destructive) {
                        pendingDelete = source.id; confirmDelete = true
                    }.buttonStyle(SpeaklyLinkButtonStyle())
                }
            }
        }
        if !query.isEmpty && !rows.contains(where: { !$0.matches(query, limit: 1).isEmpty }) {
            Text(english ? "No matching lines." : "Không tìm thấy câu phù hợp.")
        }
    }

    public var body: some View {
        // Maintain a real mounted container even when there are no rows yet.
        // A modifier on a transparent empty Group can miss the initial task.
        VStack(alignment: .leading, spacing: 8) {
            if rows.isEmpty && !failed {
                Color.clear.frame(height: 0).accessibilityHidden(true)
            }
            if failed {
                Button(english ? "Could not open the saved library. Retry" : "Không mở được kho đã lưu. Thử lại") {
                    Task { await refresh() }
                }
            }
            if !rows.isEmpty {
                let title = english ? "Saved on this device" : "Nguồn đã lưu trên máy"
                Button {
                    expanded.toggle()
                } label: {
                    Label(title, systemImage: expanded ? "chevron.up" : "chevron.down")
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(title)
                .accessibilityValue(shelfStatus)
                .accessibilityIdentifier("media.shelf")
                if expanded { entries }
            }
        }
        .task(id: revision) { await refresh() }
        .confirmationDialog(english ? "Remove this source from Speakly? Your Files stay intact."
                                    : "Xóa nguồn khỏi Speakly? Tệp gốc vẫn được giữ nguyên.",
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(english ? "Remove from library" : "Xóa khỏi kho", role: .destructive) {
                guard let id = pendingDelete else { return }
                Task {
                    do { try await MediaShelf.shared.remove(id); await refresh() } catch { failed = true }
                }
            }
            Button(english ? "Cancel" : "Hủy", role: .cancel) {}
        }
    }
}
#endif
