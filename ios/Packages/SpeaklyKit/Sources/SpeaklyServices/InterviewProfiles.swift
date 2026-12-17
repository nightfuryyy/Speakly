import Foundation
import SpeaklyCore

// Share the existing revision-checked web backup. Never persist a take,
// transcript, review, or AI request. No implicit profile writes on navigation.
public struct InterviewProfiles: InterviewProfileStore {
    private let store: ReviewSnapshotStore
    private let group = WebStudyBackup.interviewProfileGroup
    public init(store: ReviewSnapshotStore) { self.store = store }

    public func read() async throws -> InterviewSavedProfile {
        let snapshot = try await store.read()
        let profile = try snapshot.study.group(group, as: InterviewProfile.self)
        return InterviewSavedProfile(profile: profile, revision: snapshot.revision)
    }

    public func replace(_ profile: InterviewProfile?, expected: UUID?) async throws -> InterviewSavedProfile {
        let current = try await store.read()
        guard current.revision == expected else { throw ReviewDataError.staleRevision }
        var study = current.study
        if let profile {
            guard profile.remember else { throw ReviewDataError.invalidEntry }
            let bounded = profile.bounded
            try study.setGroup(group, value: bounded, includeProfile: true)
            let saved = try await store.commit(study, replacing: expected)
            return InterviewSavedProfile(profile: bounded, revision: saved.revision)
        }
        study = study.selecting(Set(study.includedGroups).subtracting([group]))
        if study.includedGroups.isEmpty {
            // An empty web backup is invalid. No non-profile group existed here.
            try study.setGroup("speakly-stars", value: [String]())
        }
        let first = try await store.commit(study, replacing: expected)
        // Rotate the single previous-generation fallback too. A simultaneous
        // restore changes the revision; reject rather than overwrite that data.
        let saved = try await store.commit(study, replacing: first.revision)
        return InterviewSavedProfile(profile: nil, revision: saved.revision)
    }
}
