import Foundation
import SpeaklyCore

public actor LocalReviewWorkspace: ReviewWorkspace {
    private let url: URL
    private let database: ReviewSnapshotStore
    private var cache: ReviewCatalog?
    private var current: (snapshot: ReviewSnapshot, page: ReviewPage)?

    public init(catalogURL: URL, store: ReviewSnapshotStore) {
        url = catalogURL
        database = store
    }

    /// Library search reads only the immutable catalog. A missing, unreadable or
    /// recovered personal snapshot must not determine which public sentences exist.
    public func bundledSearchRows() throws -> [ReviewCard] { try catalog().rows }

    private func catalog() throws -> ReviewCatalog {
        if let cache { return cache }
        let catalog = try ReviewCatalog.decode(Data(contentsOf: url))
        cache = catalog
        return catalog
    }

    private func page(_ snapshot: ReviewSnapshot) throws -> ReviewPage {
        if let current, current.snapshot == snapshot { return current.page }
        let page = try ReviewPage(snapshot.study, catalog: catalog(), revision: snapshot.revision,
                                  recovered: snapshot.recoveredPrevious)
        current = (snapshot, page)
        return page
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
