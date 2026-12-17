import Foundation

public struct InterviewSavedProfile: Sendable {
    public let profile: InterviewProfile?
    public let revision: UUID?
    public init(profile: InterviewProfile?, revision: UUID?) {
        self.profile = profile
        self.revision = revision
    }
}

public protocol InterviewProfileStore: Sendable {
    func read() async throws -> InterviewSavedProfile
    func replace(_ profile: InterviewProfile?, expected: UUID?) async throws -> InterviewSavedProfile
}
