#if !INSTALL_A
import SpeaklyCore
import SpeaklyFeatures
import SpeaklyServices
import SwiftUI

/// Always present generated practice as a draft. Opening the assistant or
/// following a local help link never calls an external service automatically.
struct StudioRoute: View {
    let english: Bool
    let client: any AIClient
    let shelf: any StudioShelf
    let context: StudioGuide.Context?
    let mediaRoot: URL
    var initialDraft: StudioDraft? = nil
    var onSettingsChanged: @MainActor () -> Void = {}

    @Environment(\.speaklyAISettingsEpoch) private var aiEpoch
    @State private var localAIEpoch: UInt64 = 0
    @State private var settings = false
    @State private var pending: StudioDraft?
    @State private var showDraft = false

    #if DEBUG && targetEnvironment(simulator)
    @State private var simulatedMedia: (any MediaPracticeService)? =
        SimulatorStudioMedia.make(arguments: ProcessInfo.processInfo.arguments)
    #endif

    var body: some View {
        Group {
            if let context {
                NativeAssistantScreen(english: english, client: client, context: context,
                                      openDraft: { draft in
                                          pending = draft
                                          showDraft = true
                                      },
                                      openSettings: { settings = true })
            } else {
                editor(initialDraft)
            }
        }
        .navigationDestination(isPresented: $showDraft) {
            editor(pending)
        }
        .navigationDestination(isPresented: $settings) {
            ManagedAISettingsScreen(english: english, ai: client)
        }
        .environment(\.speaklyAISettingsEpoch, aiEpoch &+ localAIEpoch)
        .onChange(of: settings) { _, open in
            if !open { localAIEpoch &+= 1; onSettingsChanged() }
        }
    }

    private func practiceMedia() -> any MediaPracticeService {
        #if DEBUG && targetEnvironment(simulator)
        if let simulatedMedia { return simulatedMedia }
        #endif
        return DeviceMediaService(content: mediaRoot)
    }

    private func editor(_ draft: StudioDraft?) -> some View {
        NativeStudioScreen(
            english: english, client: client, shelf: shelf, draft: draft,
            media: practiceMedia(), openSettings: { settings = true }
        )
    }
}
#endif
