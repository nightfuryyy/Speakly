import SpeaklyCore

extension ReviewSnapshotStore {
    public func dictationHistory(library: MediaLibrary) throws -> MediaDictationHistory {
        try MediaDictationHistory(read().study, library: library)
    }

    /// Serial and non-suspending, using the freshest snapshot, so another
    /// feature's settings/learned words are never overwritten by a stale view.
    public func recordDictation(
        _ submission: MediaDictationHistory.Submission, library: MediaLibrary
    ) throws -> MediaDictationHistory {
        try Task.checkCancellation()
        let original = try read()
        var history = try MediaDictationHistory(original.study, library: library)
        try history.record(submission, in: library)
        let next = try history.applying(to: original.study)
        let published = try commit(next, replacing: original.revision)
        return try MediaDictationHistory(published.study, library: library)
    }
}
