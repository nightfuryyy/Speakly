#if !INSTALL_A
import MetricKit
import SpeaklyCore

/// Apple's on-device crash and hang reports, kept only as closed codes in the support history.
/// Never stores the payload, call stacks, paths or any learner data.
nonisolated final class MetricReports: NSObject, MXMetricManagerSubscriber, Sendable {
    static let shared = MetricReports()

    func start() { MXMetricManager.shared.add(self) }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            if payload.crashDiagnostics?.isEmpty == false { SupportLog.shared.record(.crash) }
            if payload.hangDiagnostics?.isEmpty == false { SupportLog.shared.record(.hang) }
        }
    }
}
#endif
