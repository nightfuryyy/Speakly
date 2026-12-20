#if os(iOS)
import SpeaklyCore
import SpeaklyDesign
import SwiftUI

/// Keep contextual practice separate from the learner's library cursor.
/// Real recordings still use the shared PracticeModel and update history.
private nonisolated struct InContextStore: LearningStore {
    let source: any LearningStore
    func catalog() async throws -> LearningCatalog { try await source.catalog() }
    func progress() -> LearningProgress { LearningProgress() }
    func save(_ state: LearningProgress) {}
}

public struct ReviewOriginScreen: View {
    let origin: ReviewOrigin
    let english: Bool
    let review: ReviewModel
    @State private var shelf: LearningShelf
    @State private var selected: LearningDeck?
    @State private var unavailable = false

    public init(origin: ReviewOrigin, english: Bool, review: ReviewModel,
                store: any LearningStore, session: any AIClient,
                makeAudio: @escaping @MainActor (LearningCard) -> any PracticeAudio) {
        self.origin = origin
        self.english = english
        self.review = review
        let library = LearningShelf(store: InContextStore(source: store),
                                    onPractice: { id in review.change(.practice(id, SpeakingStats.localDay(Date()))) },
                                    session: session, makeAudio: makeAudio)
        _shelf = State(initialValue: library)
    }

    public var body: some View {
        Group {
            if let deck = selected {
                LearningSession(shelf: shelf, deck: deck, english: english,
                                isSaved: { card in
                                    guard let id = card.webSentenceID else { return false }
                                    return review.savedIDs.contains(id)
                                }, bookmark: { card in
                                    if let id = card.webSentenceID { review.change(.toggle(id)) }
                                })
                    .safeAreaInset(edge: .bottom) {
                        Text(english ? "Reviewing here won’t change your place in Library."
                             : "Ôn ở đây không làm đổi vị trí trong Kho bài.")
                            .font(.caption).padding(8).frame(maxWidth: .infinity).background(SpeaklyWeb.surface)
                    }
            } else if unavailable {
                ContentUnavailableView(english ? "Original lesson unavailable" : "Chưa mở được bài gốc",
                                       systemImage: "book.closed")
            } else {
                ProgressView()
            }
        }
        .task {
            guard selected == nil else { return }
            await shelf.load()
            guard !Task.isCancelled else { return }
            guard let catalog = shelf.catalog, let target = origin.locate(in: catalog) else {
                unavailable = true
                return
            }
            shelf.change { $0.select(target.index, in: target.deck) }
            selected = target.deck
        }
    }
}
#endif
