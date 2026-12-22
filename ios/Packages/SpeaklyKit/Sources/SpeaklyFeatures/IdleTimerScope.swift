#if os(iOS)
import SwiftUI
import UIKit

/// Reference-counted screen-awake lease for timed speaking drills (e.g. Retell 4-3-2)
/// and active recordings. Releases cleanly on disappear or backgrounding.
@MainActor
final class IdleTimerCoordinator {
    static let shared = IdleTimerCoordinator()
    private var activeLeases: Set<UUID> = []

    private init() {}

    func setActive(_ active: Bool, lease: UUID) {
        if active { activeLeases.insert(lease) } else { activeLeases.remove(lease) }
        UIApplication.shared.isIdleTimerDisabled = !activeLeases.isEmpty
    }
}

private struct IdleTimerModifier: ViewModifier {
    let active: Bool
    @State private var lease = UUID()
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        let shouldHold = active && scenePhase == .active
        content
            .onAppear { IdleTimerCoordinator.shared.setActive(shouldHold, lease: lease) }
            .onChange(of: shouldHold) { _, hold in
                IdleTimerCoordinator.shared.setActive(hold, lease: lease)
            }
            .onDisappear { IdleTimerCoordinator.shared.setActive(false, lease: lease) }
    }
}

public extension View {
    func keepScreenAwake(_ active: Bool) -> some View {
        modifier(IdleTimerModifier(active: active))
    }
}
#endif
