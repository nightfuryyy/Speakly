#if DEBUG && os(iOS) && targetEnvironment(simulator)
import Foundation
import SpeaklyCore
import SwiftUI

public struct SimulatorMediaPicker: View {
    let choices: [SimulatorMediaChoice]
    let prefix: String
    let pick: (SimulatorMediaChoice?) -> Void

    public init(choices: [SimulatorMediaChoice], prefix: String,
                pick: @escaping (SimulatorMediaChoice?) -> Void) {
        self.choices = choices
        self.prefix = prefix
        self.pick = pick
    }

    public var body: some View {
        NavigationStack {
            List {
                ForEach(choices) { option in
                    Button(option.rawValue) { pick(option) }
                        .accessibilityIdentifier(prefix + option.rawValue)
                }
            }
            .navigationTitle("Synthetic media picker")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { pick(nil) }
                        .accessibilityIdentifier(prefix + "cancel")
                }
            }
        }
    }
}
#endif
