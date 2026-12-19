import SwiftUI
#if !INSTALL_A
import SpeaklyCore
import SpeaklyFeatures
import SpeaklyDesign
import Speech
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
            PronunciationPreferences(english: english)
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
        #if !INSTALL_A
        .scrollContentBackground(.hidden)
        .speaklyPage()
        .tint(SpeaklyWeb.accentDark)
        #endif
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

#if !INSTALL_A
private struct PronunciationPreferences: View {
    let english: Bool
    @Environment(ReviewModel.self) private var review: ReviewModel?
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @AppStorage("speakly.readAlong.auto") private var auto = false
    @State private var permission = SFSpeechRecognizer.authorizationStatus()
    @State private var supported: Bool?
    private func t(_ vi: String, _ en: String) -> String { english ? en : vi }

    private var status: String {
        if supported == false { return t("Chưa hỗ trợ trên máy", "Unavailable on device") }
        switch permission {
        case .authorized: return t("Đã cấp quyền", "Allowed")
        case .restricted: return t("Bị giới hạn", "Restricted")
        case .denied: return t("Đã tắt", "Off")
        default: return t("Chưa cấp quyền", "Not requested")
        }
    }

    var body: some View {
        Section {
            NavigationLink {
                Form {
                    Section(t("Nghe mẫu", "Examples")) {
                        LabeledContent(t("Giọng máy", "Device voice"), value: t("Anh Mỹ", "US English"))
                        if let review, let page = review.page {
                            Picker(t("Tốc độ", "Speed"), selection: Binding(
                                get: { page.pace },
                                set: { if $0 != page.pace { review.change(.pace($0)) } }
                            )) {
                                ForEach(SamplePace.allCases, id: \.self) { pace in
                                    Text(pace.label).tag(pace)
                                }
                            }
                            .disabled(!review.canEdit)
                            .accessibilityIdentifier("settings.samplePace")
                        }
                        Text(t("Dùng chung cho Hôm nay và luyện âm. Bản ghi của bạn luôn phát ở tốc độ gốc.",
                               "Shared by Today and sound practice. Your own recording plays at its original speed."))
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Section(t("Đọc theo câu mẫu", "Read along")) {
                        Toggle(t("Tự chép sau khi dừng ghi", "Transcribe after recording"), isOn: $auto)
                            .accessibilityIdentifier("settings.autoReadAlong")
                        LabeledContent(t("Nhận dạng tiếng Anh Mỹ", "US English speech"), value: status)
                        Text(t("Chép trên máy tối đa 45 giây. Lần đầu, nhấn Chép sau khi ghi để cấp quyền. Tỉ lệ khớp so sánh từ với câu mẫu, không đánh giá âm vị.",
                               "Up to 45 seconds on device. Tap Transcribe after recording to allow speech recognition the first time. Match compares words, not pronunciation."))
                            .font(.footnote).foregroundStyle(.secondary)
                        if permission == .denied, let url = URL(string: UIApplication.openSettingsURLString) {
                            Button(t("Mở Cài đặt iOS", "Open iOS Settings")) { openURL(url) }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
                .speaklyPage()
                .navigationTitle(t("Phát âm", "Pronunciation"))
                .task(id: phase) {
                    guard phase == .active else { return }
                    permission = SFSpeechRecognizer.authorizationStatus()
                    supported = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))?.supportsOnDeviceRecognition ?? false
                }
            } label: {
                Label(t("Phát âm và chép lời", "Pronunciation and transcription"), systemImage: "waveform.badge.mic")
            }
            .accessibilityIdentifier("settings.pronunciation")
        }
    }
}
#endif
