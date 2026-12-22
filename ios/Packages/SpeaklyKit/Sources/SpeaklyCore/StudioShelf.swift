import Foundation

public struct StudioSavedExercise: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let exercise: StudioExercise

    public init(id: UUID, exercise: StudioExercise) {
        self.id = id
        self.exercise = exercise
    }
}

public enum StudioShelfLimit {
    public static let exercises = 30
}

public protocol StudioShelf: Sendable {
    func saved() async throws -> [StudioSavedExercise]
    func save(_ exercise: StudioExercise) async throws -> StudioSavedExercise
    func remove(id: UUID) async throws
    /// Does not save or mutate; callers display the validated exercise and ask before saving.
    func prepareFile(at url: URL) async throws -> StudioExercise
}
