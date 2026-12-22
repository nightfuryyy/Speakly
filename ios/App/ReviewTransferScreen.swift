#if !INSTALL_A
import Accessibility
import CoreTransferable
import Foundation
import SpeaklyCore
import SpeaklyServices
import SpeaklyDesign
import SwiftUI
import UniformTypeIdentifiers

/// Export only validated JSON, without handing the system an internal snapshot file or a sandbox path.
private nonisolated struct ReviewJSONExport: Transferable {
    let prepared: ReviewPreparedExport
    let filename: String
    #if DEBUG && targetEnvironment(simulator) && !INSTALL_A
    let fixtureSummary: String?
    #endif

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try await $0.prepared.bytesForTransfer() }
    }
}

@MainActor
struct ReviewTransferScreen: View {
    let store: ReviewSnapshotStore
    let english: Bool
    let starterIDs: Set<String>
    let onChanged: @MainActor () -> Void
    let onCriticalChange: @MainActor (Bool) -> Void

    private enum Preview {
        case restoring(ReviewImportPreview)
        case exporting(ReviewExportPreview)
    }

    private enum Work: Equatable {
        case reading, preparing, committing
    }

    @State private var pendingImport: ReviewTransferKind?
    @State private var includeProfileOnImport = false
    @State private var importIncludesProfile = false
    @State private var importerPresented = false
    @State private var exporterPresented = false
    @State private var exportItem: ReviewJSONExport?
    @State private var preview: Preview?
    @State private var selected: Set<String> = []
    @State private var confirmReplace = false
    @State private var work: Work?
    @State private var workID: UUID?
    @State private var task: Task<Void, Never>?
    @State private var status: String?
    #if DEBUG && targetEnvironment(simulator) && !INSTALL_A
    @Environment(\.dynamicTypeSize) private var fixtureSystemType
    @State private var fixturePicker = false
    @State private var fixtureChoice = SimulatorReviewFiles.Choice.canceled
    @State private var fixtureExporter = false
    #endif

    init(store: ReviewSnapshotStore, english: Bool, starterIDs: Set<String>,
         onChanged: @escaping @MainActor () -> Void,
         onCriticalChange: @escaping @MainActor (Bool) -> Void = { _ in }) {
        self.store = store
        self.english = english
        self.starterIDs = starterIDs
        self.onChanged = onChanged
        self.onCriticalChange = onCriticalChange
    }

    private var profile: String { WebStudyBackup.interviewProfileGroup }
    private var busy: Bool { work != nil || importerPresented || exporterPresented }
    private func copy(_ vi: String, _ en: String) -> String { english ? en : vi }

    var body: some View {
        SpeaklyForm {
            if let work {
                Section {
                    ProgressView(workMessage(work))
                        .accessibilityIdentifier("review.transfer.progress")
                    if work != .committing {
                        Button(copy("Dừng chờ", "Stop waiting"), role: .cancel) { cancelWork() }
                            .accessibilityIdentifier("review.transfer.stop")
                    }
                }
            } else if let status {
                Section {
                    Text(status).accessibilityIdentifier("review.transfer.status")
                }
            }

            Group {
                switch preview {
                case nil: choices
                case .restoring(let value): importSummary(value)
                case .exporting(let value): exportSummary(value)
                }
            }
            .disabled(busy)
        }
        .id(preview != nil)
        .navigationTitle(copy("Sao lưu và khôi phục", "Backup and restore"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(work == .committing)
        .onChange(of: busy || preview != nil || confirmReplace, initial: true) { _, active in
            onCriticalChange(active)
        }
        .fileImporter(isPresented: $importerPresented, allowedContentTypes: [.json],
                      allowsMultipleSelection: false, onCompletion: imported, onCancellation: canceledImport)
        .fileExporter(isPresented: $exporterPresented, item: exportItem, contentTypes: [.json],
                      defaultFilename: exportItem?.filename, onCompletion: exported,
                      onCancellation: canceledExport)
        #if DEBUG && targetEnvironment(simulator) && !INSTALL_A
        .environment(\.dynamicTypeSize, SimulatorReviewFiles.largeText ? .accessibility3 : fixtureSystemType)
        .sheet(isPresented: $fixturePicker, onDismiss: finishFixturePick) { fixturePickScreen }
        .sheet(isPresented: $fixtureExporter, onDismiss: {
            if exportItem != nil { canceledExport() }
        }) { fixtureExportScreen }
        #endif
        .alert(copy("Thay thế dữ liệu đã chọn?", "Replace the selected data?"), isPresented: $confirmReplace) {
            Button(copy("Hủy", "Cancel"), role: .cancel) {}
            Button(copy("Thay thế dữ liệu", "Replace data"), role: .destructive) { applyImport() }
                .accessibilityIdentifier("review.transfer.replace")
        } message: {
            Text(copy(
                "\(selected.count) nhóm được chọn sẽ thay thế dữ liệu tương ứng trên iPhone. Nhóm bỏ chọn không thay đổi.",
                "The \(selected.count) selected groups will replace the corresponding data on this iPhone. Unselected groups stay as they are."
            ))
        }
        .onDisappear {
            if let work, work != .committing { cancelWork(announce: false) }
        }
    }

    private var choices: some View {
        Group {
            Section(copy("Chuyển dữ liệu giữa web và iPhone", "Move study data between web and iPhone")) {
                HStack {
                    Text(copy("Dùng tệp JSON do Speakly xuất.", "Use JSON files exported by Speakly."))
                        .foregroundStyle(SpeaklyWeb.muted)
                    Spacer(minLength: 0)
                    SpeaklyInfoButton(copy("Tệp sao lưu chứa gì", "What a backup contains"), message: copy(
                        "Speakly không đưa khóa API, bản ghi âm, bản chép lời từ mic hay cài đặt AI vào tệp. Thẻ tự tạo và hồ sơ có thể chứa thông tin bạn đã nhập.",
                        "Speakly never exports API keys, recordings, microphone transcripts or AI settings. Your own cards and profile may include text you entered."))
                }
            }
            Section {
                Button {
                    startImport(.study)
                } label: {
                    Label(copy("Chọn tệp sao lưu", "Choose backup file"), systemImage: "square.and.arrow.up")
                }.accessibilityIdentifier("review.transfer.import.study")

                Toggle(copy("Cho phép nhập hồ sơ phỏng vấn", "Allow importing the interview profile"),
                       isOn: $includeProfileOnImport)
                    .accessibilityIdentifier("review.transfer.import.profile")

                Button {
                    startImport(.flashcards)
                } label: {
                    Label(copy("Chọn tệp thẻ ôn", "Choose flashcard file"), systemImage: "rectangle.on.rectangle")
                }.accessibilityIdentifier("review.transfer.import.flashcards")
            } header: {
                Text(copy("Nhập từ Tệp", "Import from Files"))
            } footer: {
                Text(copy("Xem trước rồi chọn dữ liệu cần nhập. Tối đa 20 MB cho bản sao lưu, 10 MB cho tệp thẻ. "
                              + "Hỗ trợ câu, thẻ, lịch ôn, thống kê nói, tốc độ, hồ sơ và điểm nghe chép. "
                              + "Chỉ chuyển lỗi nghe chép của bài có sẵn. Không chuyển Buổi 5 phút, bộ lọc hay bài luyện riêng.",
                          "Preview before applying. Up to 20 MB per backup or 10 MB per deck. "
                              + "Supports saved sentences, cards, reviews, speaking stats, speed, profile and dictation scores. "
                              + "Only mistakes from bundled dictation are transferred. Five-minute progress, filters and custom drills are excluded."))
            }
            Section {
                Button {
                    startExport(.study)
                } label: {
                    Label(copy("Sao lưu dữ liệu học", "Back up study data"), systemImage: "square.and.arrow.down")
                }.accessibilityIdentifier("review.transfer.export.study")
                Button {
                    startExport(.flashcards)
                } label: {
                    Label(copy("Xuất thẻ ôn", "Export flashcards"), systemImage: "rectangle.on.rectangle")
                }.accessibilityIdentifier("review.transfer.export.flashcards")
            } header: {
                Text(copy("Xuất ra Tệp", "Export to Files"))
            } footer: {
                Text(copy("Chọn nơi lưu trong Tệp. Nếu chọn iCloud Drive, tệp có thể được đồng bộ ở đó.",
                          "Choose where to save in Files. If you choose iCloud Drive, the file may sync there."))
            }
        }
    }

    @ViewBuilder private func importSummary(_ value: ReviewImportPreview) -> some View {
        Section(value.kind == .study ? copy("Xem trước khôi phục", "Preview restore")
                                     : copy("Xem trước nhập thẻ", "Preview card import")) {
            if value.kind == .study {
                Text(copy("Chỉ các nhóm được chọn sẽ được thay thế trên iPhone. Dữ liệu trên web không thay đổi.",
                          "Only selected groups on this iPhone will be replaced. Nothing changes on the web."))
                if value.skippedInterviewProfile {
                    Text(copy("Hồ sơ phỏng vấn không được nhập.", "The interview profile will not be imported."))
                        .foregroundStyle(SpeaklyWeb.muted)
                }
                let unsupported = value.skippedGroupCount - (value.skippedInterviewProfile ? 1 : 0)
                if unsupported > 0 {
                    Text(copy("Đã bỏ qua nhóm không hỗ trợ: \(unsupported).",
                              "Unsupported groups skipped: \(unsupported)."))
                        .foregroundStyle(SpeaklyWeb.muted)
                }
            } else {
                Text(copy("Thẻ mới: \(value.addedCards) · Lịch ôn được khôi phục: \(value.restoredSchedules)",
                          "New cards: \(value.addedCards) · Review dates restored: \(value.restoredSchedules)"))
                Text(copy("Thẻ trùng và lịch ôn đang có không bị thay thế.",
                          "Existing cards and review dates stay as they are."))
                    .foregroundStyle(SpeaklyWeb.muted)
                if value.addedCards == 0 && value.restoredSchedules == 0 {
                    Text(copy("Không có thẻ hoặc lịch ôn mới trong tệp này.",
                              "There are no new cards or review dates in this file."))
                }
            }
            recoveredNotice(value.recoveredPrevious)
        }
        if value.kind == .study { groupSelection(value.availableGroups) }
        Section {
            if value.kind == .study {
                Button(copy("Khôi phục nhóm đã chọn", "Restore selected groups"), role: .destructive) {
                    confirmReplace = true
                }
                .disabled(selected.isEmpty)
                .accessibilityIdentifier("review.transfer.restore")
            } else {
                Button(copy("Nhập thẻ và lịch ôn", "Import cards and review dates")) { applyImport() }
                    .disabled(value.addedCards == 0 && value.restoredSchedules == 0)
                    .accessibilityIdentifier("review.transfer.merge")
            }
            cancelPreview
        }
    }

    @ViewBuilder private func exportSummary(_ value: ReviewExportPreview) -> some View {
        Section(copy("Xem trước tệp xuất", "Preview export")) {
            if value.kind == .flashcards {
                Text(copy("Thẻ tự tạo: \(value.cardCount) · Mục có lịch ôn: \(value.scheduledCount)",
                          "Custom cards: \(value.cardCount) · Scheduled entries: \(value.scheduledCount)"))
            } else if value.availableGroups.isEmpty {
                Text(copy("Chưa có dữ liệu học để sao lưu.", "There is no study data to back up yet."))
            } else {
                Text(copy("Chỉ các nhóm được chọn mới có trong tệp.",
                          "Only selected groups will be included in the file."))
            }
            recoveredNotice(value.recoveredPrevious)
        }
        if value.kind == .study && !value.availableGroups.isEmpty { groupSelection(value.availableGroups) }
        Section {
            Button(copy("Lưu vào Tệp", "Save to Files")) { exportData(value) }
                .disabled(value.kind == .study ? selected.isEmpty
                          : value.cardCount == 0 && value.scheduledCount == 0)
                .accessibilityIdentifier("review.transfer.save")
            cancelPreview
        }
    }

    @ViewBuilder private func recoveredNotice(_ recovered: Bool) -> some View {
        if recovered {
            Text(copy("Đang dùng bản dữ liệu cũ hơn trên máy vì bản mới nhất không đọc được.",
                      "Using an earlier local snapshot because the latest one could not be read."))
                .foregroundStyle(SpeaklyWeb.muted)
        }
    }

    private func groupSelection(_ groups: [String]) -> some View {
        Section {
            ForEach(groups, id: \.self) { group in
                Toggle(isOn: Binding(
                    get: { selected.contains(group) },
                    set: { if $0 { selected.insert(group) } else { selected.remove(group) } }
                )) {
                    Text(groupLabel(group))
                }
                .accessibilityIdentifier("review.transfer.group." + group)
            }
        } header: {
            Text(copy("Nhóm dữ liệu được chọn: \(selected.count)",
                      "Selected data groups: \(selected.count)"))
        }
    }

    private var cancelPreview: some View {
        Button(copy("Hủy", "Cancel"), role: .cancel) {
            let isImport: Bool
            if case .restoring = preview { isImport = true } else { isImport = false }
            clearPreview()
            notice(isImport ? copy("Đã hủy nhập. Dữ liệu không thay đổi.", "Import canceled. Nothing was changed.")
                            : copy("Đã hủy xuất.", "Export canceled."))
        }
        .accessibilityIdentifier("review.transfer.cancel")
    }

    private func groupLabel(_ group: String) -> String {
        switch group {
        case "speakly-dictation": copy("Kết quả nghe chép", "Dictation results")
        case "speakly-dictation-mistakes": copy("Lỗi nghe chép", "Dictation mistakes")
        case "speakly-drills": copy("Bài nói đã hoàn thành", "Completed speaking lessons")
        case "speakly-five-minute": copy("Tiến độ Buổi 5 phút", "Five-minute session progress")
        case "speakly-flashcards": copy("Thẻ ôn và lịch ôn thẻ", "Flashcards and their review dates")
        case profile: copy("Hồ sơ phỏng vấn (có thể chứa thông tin cá nhân)",
                           "Interview profile (may contain personal information)")
        case "speakly-library-filters": copy("Bộ lọc thư viện", "Library filters")
        case "speakly-rate": copy("Tốc độ nghe", "Playback speed")
        case "speakly-review": copy("Lịch ôn câu", "Sentence review dates")
        case "speakly-stars": copy("Câu đã lưu", "Saved sentences")
        case "speakly-stats": copy("Thống kê học", "Study statistics")
        default: copy("Dữ liệu học", "Study data")
        }
    }

    private func startImport(_ kind: ReviewTransferKind) {
        guard !busy else { return }
        status = nil
        pendingImport = kind
        importIncludesProfile = kind == .study && includeProfileOnImport
        includeProfileOnImport = false
        #if DEBUG && targetEnvironment(simulator) && !INSTALL_A
        if SimulatorReviewFiles.run != nil {
            fixtureChoice = .canceled
            fixturePicker = true
            return
        }
        #endif
        importerPresented = true
    }

    private func imported(_ result: Result<[URL], any Error>) {
        guard let kind = pendingImport else { return }
        pendingImport = nil
        let include = importIncludesProfile
        importIncludesProfile = false
        switch result {
        case .failure(let error): showError(error, for: .reading)
        case .success(let urls):
            guard urls.count == 1, let url = urls.first else {
                showError(ReviewDataError.invalidDocument, for: .reading)
                return
            }
            run(.reading) {
                try await ReviewFileTransfer.prepareImport(url: url, kind: kind, store: store,
                                                           includeProfile: include, starterIDs: starterIDs)
            } then: { value in
                selected = Set(value.availableGroups)
                preview = .restoring(value)
                AccessibilityNotification.Announcement(copy("Tệp đã sẵn sàng để xem trước.",
                                                            "The file is ready to preview.")).post()
            }
        }
    }

    private func canceledImport() {
        pendingImport = nil
        importIncludesProfile = false
        notice(copy("Đã hủy nhập. Dữ liệu không thay đổi.", "Import canceled. Nothing was changed."))
    }

    private func startExport(_ kind: ReviewTransferKind) {
        run(.preparing) {
            try await ReviewFileTransfer.prepareExport(kind: kind, store: store)
        } then: { value in
            selected = Set(value.availableGroups).subtracting([profile])
            preview = .exporting(value)
            AccessibilityNotification.Announcement(copy("Đã sẵn sàng để chọn nhóm xuất.",
                                                        "Ready to choose what to export.")).post()
        }
    }

    private func exportData(_ value: ReviewExportPreview) {
        let groups = selected
        let include = groups.contains(profile)
        let day = String(Date().ISO8601Format().prefix(10))
        let filename = "speakly-" + (value.kind == .study ? "backup-" : "cards-") + day
        run(.preparing) {
            let prepared = try await value.prepareTransfer(selecting: groups, includeProfile: include)
            #if DEBUG && targetEnvironment(simulator) && !INSTALL_A
            let summary: String?
            if SimulatorReviewFiles.run != nil {
                let bytes = try await prepared.bytesForTransfer()
                summary = (try? SimulatorReviewFiles.outputSummary(bytes)) ?? "Invalid synthetic export"
            } else {
                summary = nil
            }
            return ReviewJSONExport(prepared: prepared, filename: filename, fixtureSummary: summary)
            #else
            return ReviewJSONExport(prepared: prepared, filename: filename)
            #endif
        } then: { item in
            exportItem = item
            #if DEBUG && targetEnvironment(simulator) && !INSTALL_A
            if item.fixtureSummary != nil {
                fixtureExporter = true
                return
            }
            #endif
            exporterPresented = true
        }
    }

    private func exported(_ result: Result<URL, any Error>) {
        exportItem = nil
        switch result {
        case .success:
            clearPreview()
            notice(copy("Đã lưu tệp.", "File saved."))
        case .failure(let error):
            if (error as? ReviewDataError) == .staleRevision {
                showError(error, for: .preparing)
            } else {
                // Files can wrap errors from the transfer callback. Never let a
                // failed handoff silently reuse an older selection or its profile opt-in.
                clearPreview()
                notice(copy("Không lưu được tệp. Hãy chọn lại nhóm dữ liệu và thử lại.",
                            "Could not save the file. Choose the data groups again and retry."))
            }
        }
    }

    private func canceledExport() {
        exportItem = nil
        notice(copy("Đã hủy lưu tệp.", "File save canceled."))
    }

    private func applyImport() {
        guard case .restoring(let value) = preview else { return }
        let groups = selected
        run(.committing) {
            try await store.commitTransfer(value, selecting: groups)
        } then: { _ in
            clearPreview()
            onChanged()
            notice(value.kind == .study ? copy("Đã khôi phục các nhóm đã chọn.", "Selected data restored.")
                                        : copy("Đã nhập thẻ và lịch ôn mới.", "New cards and review dates imported."))
        }
    }

    private func run<T: Sendable>(_ stage: Work,
                                  _ operation: @escaping @MainActor () async throws -> T,
                                  then completion: @escaping @MainActor (T) -> Void) {
        guard work == nil else { return }
        let id = UUID()
        workID = id
        work = stage
        status = nil
        task = Task { @MainActor in
            do {
                let value = try await operation()
                guard workID == id, !Task.isCancelled else { return }
                finishWork()
                completion(value)
            } catch {
                guard workID == id, !Task.isCancelled else { return }
                finishWork()
                showError(error, for: stage)
            }
        }
    }

    private func finishWork() {
        work = nil
        workID = nil
        task = nil
    }

    private func cancelWork(announce: Bool = true) {
        guard let work, work != .committing else { return }
        task?.cancel()
        finishWork()
        if announce {
            notice(copy("Đã dừng chờ. Dữ liệu không thay đổi.", "Stopped waiting. Nothing was changed."))
        }
    }

    private func clearPreview() {
        preview = nil
        selected = []
    }

    private func notice(_ message: String) {
        status = message
        AccessibilityNotification.Announcement(message).post()
    }

    #if DEBUG && targetEnvironment(simulator) && !INSTALL_A
    private var fixturePickScreen: some View {
        NavigationStack {
            SpeaklyList {
                Button("Valid synthetic fixture") {
                    fixtureChoice = .valid
                    fixturePicker = false
                }.accessibilityIdentifier("review.fixture.import.valid")
                Button("Invalid synthetic fixture") {
                    fixtureChoice = .invalid
                    fixturePicker = false
                }.accessibilityIdentifier("review.fixture.import.invalid")
                Button("Cancel synthetic picker", role: .cancel) {
                    fixtureChoice = .canceled
                    fixturePicker = false
                }.accessibilityIdentifier("review.fixture.import.cancel")
            }
            .navigationTitle("Speakly test picker")
        }
    }

    private func finishFixturePick() {
        guard let pendingImport else { return }
        if fixtureChoice == .canceled {
            canceledImport()
            return
        }
        do { imported(.success([try SimulatorReviewFiles.input(kind: pendingImport, choice: fixtureChoice)])) }
        catch { imported(.failure(error)) }
    }

    private var fixtureExportScreen: some View {
        NavigationStack {
            SpeaklyList {
                if let item = exportItem, let summary = item.fixtureSummary {
                    Text(summary).accessibilityIdentifier("review.fixture.export.summary")
                    Button("Save synthetic fixture") {
                        run(.preparing) {
                            do {
                                let bytes = try await item.prepared.bytesForTransfer()
                                return Result<URL, any Error>.success(try SimulatorReviewFiles.write(bytes))
                            } catch {
                                return Result<URL, any Error>.failure(error)
                            }
                        } then: { result in
                            exported(result)
                            fixtureExporter = false
                        }
                    }
                    .disabled(work != nil)
                    .accessibilityIdentifier("review.fixture.export.save")
                }
                Button("Cancel synthetic export", role: .cancel) {
                    cancelWork(announce: false)
                    canceledExport()
                    fixtureExporter = false
                }.accessibilityIdentifier("review.fixture.export.cancel")
            }
            .navigationTitle("Speakly test exporter")
        }
        .interactiveDismissDisabled(work != nil)
    }
    #endif

    private func workMessage(_ work: Work) -> String {
        switch work {
        case .reading: copy("Đang đọc và kiểm tra tệp…", "Checking the file…")
        case .preparing: copy("Đang chuẩn bị tệp…", "Preparing the file…")
        case .committing: copy("Đang lưu dữ liệu trên iPhone…", "Saving data on this iPhone…")
        }
    }

    private func showError(_ error: any Error, for work: Work) {
        switch error as? ReviewDataError {
        case .staleRevision:
            if case .exporting = preview {
                clearPreview()
                exportItem = nil
                notice(copy("Dữ liệu đã đổi. Hãy xem lại và chọn lại các nhóm trước khi xuất.",
                            "The data changed. Review and choose the groups again before exporting."))
            } else {
                clearPreview()
                notice(copy("Dữ liệu đã đổi từ lúc xem trước. Hãy chọn và xem lại tệp trước khi áp dụng.",
                            "The data changed after previewing. Choose the file again to review it before applying."))
            }
        case .recoveryRequired:
            clearPreview()
            notice(copy("Bản lưu trước chỉ đọc. Hãy khôi phục từ tệp sao lưu dữ liệu học trước khi nhập thẻ.",
                        "The earlier snapshot is read-only. Restore a study backup before importing flashcards."))
        case .fileTooLarge:
            notice(copy("Tệp quá lớn. Giới hạn 20 MB với sao lưu và 10 MB với thẻ ôn.",
                        "This file is too large. The limit is 20 MB for backups and 10 MB for decks."))
        case .emptyBackup:
            if work == .reading {
                notice(copy("Tệp không có dữ liệu học để nhập. Nếu tệp chỉ có hồ sơ phỏng vấn, hãy bật cho phép nhập hồ sơ rồi chọn lại.",
                            "This file has no study data to import. If it only contains an interview profile, allow profile import and choose the file again."))
            } else {
                notice(copy("Chưa chọn dữ liệu để chuyển.", "No data was selected to transfer."))
            }
        case .invalidDocument, .unsupportedVersion, .invalidGroup, .invalidEntry:
            notice(copy("Không đọc được dữ liệu Speakly trong tệp. Hãy kiểm tra loại tệp đã chọn.",
                        "Could not read Speakly data from this file. Check that you chose the right file type."))
        case .unreadableSnapshot:
            notice(copy("Không đọc được dữ liệu hiện có trên iPhone.",
                        "Could not read the current data on this iPhone."))
        default:
            switch work {
            case .reading:
                notice(copy("Không mở được tệp. Kiểm tra tệp đã tải xuống trong ứng dụng Tệp.",
                            "Could not open the file. Check that it has downloaded in the Files app."))
            case .preparing:
                notice(copy("Chưa tạo được tệp. Thử lại hoặc kiểm tra dung lượng trống.",
                            "Could not prepare the file. Try again or check available storage."))
            case .committing:
                notice(copy("Không xác nhận được dữ liệu đã lưu. Kiểm tra lại kho ôn trước khi thử lại.",
                            "Could not confirm that data was saved. Check your review library before trying again."))
            }
        }
    }
}
#endif
