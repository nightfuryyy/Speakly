#if !INSTALL_A
import OSLog
import SpeaklyCore
import SpeaklyDesign
import SwiftUI
import UIKit

/// App-level metadata never includes bundle/team identifiers or device names.
@MainActor @Observable
final class SessionDiagnostics {
    private(set) var report = SupportReport()
    private let audio = Logger(subsystem: "Speakly", category: "practice")
    private let storage = Logger(subsystem: "Speakly", category: "storage")
    private let notifications = Logger(subsystem: "Speakly", category: "reminders")

    func add(_ code: SupportReport.Code) {
        report.append(code)
        switch code {
        case .library, .position, .conflict: storage.debug("\(code.rawValue, privacy: .public)")
        case .reminder: notifications.debug("\(code.rawValue, privacy: .public)")
        default: audio.debug("\(code.rawValue, privacy: .public)")
        }
    }

    func clear() { report.clear() }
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
                Text(t("Xem tối đa 24 lỗi gần đây của bài mở đầu, tiến độ và nhắc ôn trong phiên này. Không có nội dung bài, bản thu hay khóa cá nhân.",
                       "Up to 24 recent issues with the first lesson, progress and reminders this session. No lesson text, recordings or personal keys."))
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
