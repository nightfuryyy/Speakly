import Foundation
import Observation
import SpeaklyCore

/// A single local preference, shared across supported screens. No transport is
/// owned by this object. Instantiating it, reopening a view, choosing a source,
/// or reconnecting cannot send a request. Public responses live only in memory.
@MainActor @Observable
public final class PublicSourceSelection {
    public private(set) var preferred: PublicLessonSource
    private var cache = PublicCurriculumCache()
    // Keep the previous snapshot for refresh integrity checks, but use the
    // bundle after an interrupted pronunciation download until a new success.
    private var bundledFallback = Set<CurriculumKind>()
    @ObservationIgnored private var pending: [CurriculumKind: UUID] = [:]
    @ObservationIgnored private let preferences: (any PublicSourcePreferenceStore)?

    public init(preferences: (any PublicSourcePreferenceStore)? = nil) {
        self.preferences = preferences
        preferred = preferences?.read() ?? .bundled
    }

    public var downloads: [PublicCurriculum] {
        guard preferred == .online else { return [] }
        return CurriculumKind.loadable.compactMap { snapshot($0) }
    }

    public func snapshot(_ kind: CurriculumKind) -> PublicCurriculum? {
        preferred == .online && !bundledFallback.contains(kind) ? cache[kind] : nil
    }

    public func select(_ source: PublicLessonSource) {
        preferred = source
        preferences?.write(source)
        if source == .bundled {
            pending.removeAll()
            bundledFallback.removeAll()
            cache.clear()
        }
    }

    /// Grants only a request for this category. A later selection/cancel or
    /// request supersedes it, even if the underlying transport finishes late.
    func beginFetch(_ kind: CurriculumKind) -> UUID? {
        guard CurriculumKind.loadable.contains(kind) else { return nil }
        select(.online)
        let ticket = UUID()
        pending[kind] = ticket
        return ticket
    }

    func cancel(_ kind: CurriculumKind, ticket: UUID) {
        guard pending[kind] == ticket else { return }
        pending.removeValue(forKey: kind)
        if CurriculumKind.pronunciation.contains(kind) { bundledFallback.insert(kind) }
    }

    func install(_ snapshot: PublicCurriculum, ticket: UUID) throws {
        guard preferred == .online, pending[snapshot.kind] == ticket else { throw CancellationError() }
        try cache.install(snapshot)
        bundledFallback.remove(snapshot.kind)
        pending.removeValue(forKey: snapshot.kind)
    }
}

#if os(iOS)
import SpeaklyDesign
import SwiftUI

struct PublicLessonSourceLabel: View {
    let online: Bool
    let english: Bool

    var body: some View {
        Label(online ? (english ? "Downloaded public lesson" : "Bài công khai đã tải")
                     : (english ? "Bundled lesson · works offline" : "Bài có sẵn · dùng ngoại tuyến"),
              systemImage: online ? "network" : "book")
            .font(.caption).foregroundStyle(SpeaklyWeb.muted)
            .accessibilityIdentifier("curriculum.actualSource")
    }
}
#endif
