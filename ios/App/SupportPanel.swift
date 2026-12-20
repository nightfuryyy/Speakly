#if !INSTALL_A
import OSLog
import SpeaklyCore
import SpeaklyDesign
import SwiftUI
import UIKit

/// App-level metadata never includes bundle/team identifiers or device names.
/// The list mirrors the persisted SupportLog, so it survives relaunches and crashes.
@MainActor @Observable
final class SessionDiagnostics {
    private(set) var report = SupportLog.shared.current
    private let audio = Logger(subsystem: "Speakly", category: "practice")
    private let storage = Logger(subsystem: "Speakly", category: "storage")
    private let notifications = Logger(subsystem: "Speakly", category: "reminders")

    func add(_ code: SupportReport.Code) {
        // Notice level is kept by the unified log, unlike debug; the code is a closed value.
        switch code {
        case .library, .position, .conflict: storage.notice("\(code.rawValue, privacy: .public)")
        case .reminder: notifications.notice("\(code.rawValue, privacy: .public)")
        default: audio.notice("\(code.rawValue, privacy: .public)")
        }
        SupportLog.shared.record(code)
        refresh()
    }

    /// Codes recorded by services and features (AI, Live, YouTube, media) arrive here.
    func refresh() { report = SupportLog.shared.current }

    func clear() {
        SupportLog.shared.clear()
        refresh()
    }
}

struct SupportPanel: View {
    let log: SessionDiagnostics
    let english: Bool

    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    private var details: String {
        func field(_ key: String) -> String {
            Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
        }
        return log.report.preview(version: field("CFBundleShortVersionString"), build: field("CFBundleVersion"),
                                  commit: field("SpeaklyCommit"), system: UIDevice.current.systemVersion)
    }

    var body: some View {
        let preview = details
        SpeaklyForm {
            Section {
                Text(t("Xem tối đa 24 mã lỗi gần đây (ghi âm, tiến độ, nhắc ôn, AI, Live, YouTube, nhập media), giữ lại qua các lần mở app. Không có nội dung bài, bản thu hay khóa cá nhân.",
                       "Up to 24 recent issue codes (recording, progress, reminders, AI, Live, YouTube, media import), kept across app launches. No lesson text, recordings or personal keys."))
                if log.report.isEmpty {
                    Text(t("Chưa ghi nhận lỗi trong các mục này.", "No issues recorded in these areas."))
                        .accessibilityIdentifier("support.empty")
                }
                Text(preview)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
                    .accessibilityIdentifier("support.preview")
            } footer: {
                Text(t("Chỉ nội dung trên được chia sẻ khi bạn chọn nơi nhận.",
                       "Only the text shown above is shared if you choose a destination."))
            }
            ShareLink(item: preview) {
                Label(t("Chia sẻ bản chẩn đoán", "Share report"), systemImage: "square.and.arrow.up")
            }
            .accessibilityIdentifier("support.share")
            Button(t("Xóa danh sách trong app", "Clear in-app list"), role: .destructive) { log.clear() }
                .disabled(log.report.isEmpty)
                .accessibilityIdentifier("support.clear")
            Section {
                NavigationLink {
                    SpeaklyForm { InstallValidationSection(english: english, showBuildDetails: true) }
                        .navigationTitle(t("Kiểm tra cập nhật", "Update check"))
                        .navigationBarTitleDisplayMode(.inline)
                } label: {
                    Label(t("Kiểm tra cập nhật", "Update check"), systemImage: "arrow.clockwise")
                }
                .accessibilityIdentifier("support.updateCheck")
            }
        }
        .navigationTitle(t("Chẩn đoán", "Diagnostics"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
#endif
