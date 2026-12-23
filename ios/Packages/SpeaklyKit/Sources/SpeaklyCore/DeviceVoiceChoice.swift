/// Picks the clearest installed voice without needing AVFoundation, so the order can be tested.
public struct DeviceVoiceChoice: Equatable, Sendable {
    public let identifier: String
    /// `AVSpeechSynthesisVoiceQuality.rawValue`: 1 compact, 2 enhanced, 3 premium.
    public let quality: Int
    /// The voice iOS itself uses for this language.
    public let isSystemDefault: Bool

    public init(identifier: String, quality: Int, isSystemDefault: Bool) {
        self.identifier = identifier; self.quality = quality; self.isSystemDefault = isSystemDefault
    }

    /// Eloquence and the old Mac voices report the same quality as Samantha but sound like a robot.
    private var isRobotic: Bool {
        identifier.hasPrefix("com.apple.eloquence.") || identifier.hasPrefix("com.apple.speech.synthesis.voice.")
    }

    private var rank: (Int, Int, Int) { (isRobotic ? 0 : 1, quality, isSystemDefault ? 1 : 0) }

    /// A phone with nothing downloaded has many voices of equal quality: never settle that by list order.
    public static func best(_ voices: [DeviceVoiceChoice]) -> DeviceVoiceChoice? {
        voices.max { $0.rank < $1.rank }
    }
}
