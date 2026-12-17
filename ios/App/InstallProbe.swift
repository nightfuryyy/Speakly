import SwiftUI

struct InstallProbe: View {
    @AppStorage("speakly.install.probe.v1") private var marker = 0
    @AppStorage("speakly.locale") private var language = "vi"
    private var english: Bool { language == "en" }

    private func value(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "?"
    }

    var body: some View {
        Form {
            Section("Hello Speakly") {
                LabeledContent(english ? "Version" : "Phiên bản",
                               value: value("CFBundleShortVersionString"))
                LabeledContent("Build", value: value("CFBundleVersion"))
                LabeledContent("Git SHA", value: String(value("SpeaklyCommit").prefix(12)))
                LabeledContent("Bundle ID", value: Bundle.main.bundleIdentifier ?? "?")
            }
            Section(english ? "Update check" : "Kiểm tra cập nhật") {
                Stepper(value: $marker, in: 0...99) {
                    Text(english ? "Test number: \(marker)" : "Số kiểm tra: \(marker)")
                        .accessibilityIdentifier("probe.marker")
                }
                Text(english
                     ? "Choose a number. After updating, check that it is the same."
                     : "Chọn một số rồi cài bản cập nhật. Mở lại để kiểm tra số này còn nguyên.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Picker(english ? "Language" : "Ngôn ngữ", selection: $language) {
                Text("Tiếng Việt").tag("vi")
                Text("English").tag("en")
            }
        }
        .navigationTitle(english ? "About this build" : "Thông tin bản cài")
        .navigationBarTitleDisplayMode(.inline)
    }
}
