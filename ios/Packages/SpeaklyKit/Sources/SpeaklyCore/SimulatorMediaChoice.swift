#if DEBUG && os(iOS) && targetEnvironment(simulator)
import Foundation

public enum SimulatorMediaChoice: String, Identifiable, Sendable {
    case wave = "wave"
    case localVTT = "local-vtt"
    case lateVTT = "late-vtt"
    case shortVTT = "short-vtt"
    case oversized = "oversized"

    public var id: String { rawValue }
}

@MainActor
public protocol SimulatorLocalMediaFiles: AnyObject {
    var fixtureAvailable: Bool { get }
    func fixtureURL(_ option: SimulatorMediaChoice) async throws -> URL
}
#endif
