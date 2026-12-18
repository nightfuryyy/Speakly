import Foundation
import SpeaklyCore

public actor LocalReviewWorkspace: ReviewWorkspace {
    private let url: URL
    private let database: ReviewSnapshotStore
    private var cache: ReviewCatalog?

    public init(catalogURL: URL, store: ReviewSnapshotStore) {
        url = catalogURL
        database = store
    }

    private func page(_ snapshot: ReviewSnapshot) throws -> ReviewPage {
        if cache == nil { cache = try ReviewCatalog.decode(Data(contentsOf: url)) }
        guard let cache else { throw ReviewDataError.invalidDocument }
        return try ReviewPage(snapshot.study, catalog: cache, revision: snapshot.revision,
                              recovered: snapshot.recoveredPrevious)
    }

    public func open() async throws -> ReviewPage { try page(await database.read()) }

    public func save(_ change: ReviewChange, revision: UUID?) async throws -> ReviewPage {
        let snapshot = try await database.read()
        guard revision == snapshot.revision else { throw ReviewDataError.staleRevision }
        let updated = try page(snapshot).applying(change, to: snapshot.study)
        let next = try await database.commit(updated, replacing: revision)
        return try page(next)
    }
}
