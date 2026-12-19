import SwiftUI
#if !INSTALL_A
import SpeaklyCore
import SpeaklyFeatures
#endif

struct InstallProbe: View {
    #if !INSTALL_A
    let reminders: ReviewReminderModel
    let ai: any AIClient
    let diagnostics: SessionDiagnostics
    #endif
    @AppStorage("speakly.locale") private var language = "vi"
    private var english: Bool { language == "en" }

    private func value(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "?"
    }

    var body: some View {
        Form {
            Picker(english ? "Language" : "Ngôn ngữ", selection: $language) {
                Text("Tiếng Việt").tag("vi")
                Text("English").tag("en")
            }.accessibilityIdentifier("settings.language")
            #if !INSTALL_A
            Section {
                NavigationLink {
                    ManagedAISettingsScreen(english: english, ai: ai)
                } label: {
                    Label(english ? "AI settings" : "Cài đặt AI", systemImage: "sparkles")
                }
                .accessibilityIdentifier("settings.ai")
            }
            ReviewReminderSection(model: reminders, english: english)
            Section(english ? "Progress" : "Tiến độ") {
                Text(NativeAccountGate.message(english: english)).font(.callout)
                NavigationLink {
                    SupportPanel(log: diagnostics, english: english)
                } label: {
                    Label(english ? "Diagnostics" : "Chẩn đoán", systemImage: "stethoscope")
                }
                .accessibilityIdentifier("settings.diagnostics")
            }
            #endif
            Section("Speakly") {
                LabeledContent(english ? "Version" : "Phiên bản",
                               value: value("CFBundleShortVersionString"))
                LabeledContent("Build", value: value("CFBundleVersion"))
                #if INSTALL_A
                LabeledContent("Git SHA", value: String(value("SpeaklyCommit").prefix(12)))
                LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "?")
                #endif
            }
            #if INSTALL_A
            InstallValidationSection(english: english, showBuildDetails: false)
            #endif
            Section(english ? "Credits and sources" : "Giấy phép và nguồn") {
                Text("Required Notice: Copyright (c) 2026 QuanNDbk98")
                if let profile = URL(string: "https://www.linkedin.com/in/nguyenquan3007/") {
                    Link("QuanNDbk98 · LinkedIn", destination: profile)
                }
                Text("PolyForm Noncommercial 1.0.0")
                Text("https://polyformproject.org/licenses/noncommercial/1.0.0/")
                    .textSelection(.enabled)
                Text("Speakly · Piper en_US-lessac-medium")
                Text("https://huggingface.co/rhasspy/piper-voices/blob/main/en/en_US/lessac/medium/MODEL_CARD")
                    .textSelection(.enabled)
            }.font(.footnote)
        }
        .navigationTitle(english ? "Settings" : "Cài đặt")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Shared by the installation-only app and the full app's diagnostic screen.
/// Keep the original preference key so a learner can still verify an A → B update.
struct InstallValidationSection: View {
    let english: Bool
    let showBuildDetails: Bool
    @AppStorage("speakly.install.probe.v1") private var marker = 0

    var body: some View {
        Section(english ? "Update check" : "Kiểm tra cập nhật") {
            if showBuildDetails {
                let commit = Bundle.main.object(forInfoDictionaryKey: "SpeaklyCommit") as? String ?? "?"
                LabeledContent("Git SHA", value: String(commit.prefix(12)))
                LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "?")
            }
            Stepper(value: $marker, in: 0...99) {
                Text(english ? "Test number: \(marker)" : "Số kiểm tra: \(marker)")
                    .accessibilityIdentifier("probe.marker")
            }
            Text(english
                 ? "Choose a number. After updating, check that it is the same."
                 : "Chọn một số rồi cài bản cập nhật. Mở lại để kiểm tra số này còn nguyên.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }
}
