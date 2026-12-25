import LexicalCore
import SwiftUI

struct ArticleCheckCard: View {
    @Environment(LearningStore.self) private var store
    let word: Word
    let example: Example?
    let onAnswer: (Rating, Double) -> Void
    @State private var shownAt = ContinuousClock.now

    var body: some View {
        RecallCard(word: word, example: example) {
            if store.countsAfterReading(word) {
                RatingButtons(word: word, onRate: answer)
            } else {
                RecallButtons { recalled in answer(recalled ? .good : .again) }
            }
        }
    }

    private func answer(_ rating: Rating) {
        onAnswer(rating, (ContinuousClock.now - shownAt) / .seconds(1))
    }
}
