import SwiftUI
#if !INSTALL_A
import SpeaklyCore
import SpeaklyFeatures
import SpeaklyServices
#endif

@main
struct SpeaklyApp: App {
    #if !INSTALL_A
    @AppStorage("speakly.locale") private var language = "vi"
    @State private var model: PracticeModel

    init() {
        let root = Bundle.main.bundleURL.appendingPathComponent("Lesson")
        var directory = URL.applicationSupportDirectory
        let audio: any PracticeAudio
        #if DEBUG && targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("-uiTesting") {
            directory = directory.appendingPathComponent("Smoke")
            audio = TestAudio()
        } else {
            audio = DeviceAudio(content: root)
        }
        #else
        audio = DeviceAudio(content: root)
        #endif
        let repository = LocalStore(content: root, directory: directory)
        _model = State(initialValue: PracticeModel(store: repository, audio: audio))
    }
    #endif

    var body: some Scene {
        WindowGroup {
            NavigationStack {
                #if INSTALL_A
                InstallProbe()
                #else
                PracticeScreen(model: model, english: language == "en")
                    .navigationTitle("Speakly")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        NavigationLink {
                            InstallProbe()
                        } label: {
                            Label(language == "en" ? "Settings" : "Cài đặt", systemImage: "gearshape")
                        }
                        .accessibilityIdentifier("settings.open")
                        .disabled(model.mode != .idle)
                    }
                #endif
            }
        }
    }
}
