import Foundation

public enum MicLevel {
    /// Speech sits around -40 to -15 dBFS, so a linear RMS value barely moves a meter.
    /// Map -50 dBFS and below to 0, and -15 dBFS and above to 1.
    public static func display(_ rms: Float) -> Double {
        guard rms.isFinite, rms > 0 else { return 0 }
        return min(1, max(0, (20 * log10(Double(rms)) + 50) / 35))
    }
}
