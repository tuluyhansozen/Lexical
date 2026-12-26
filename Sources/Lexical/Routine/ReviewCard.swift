import LexicalCore
import SwiftUI

/// One review, answered from memory or by typing. Measures how long it takes.
struct ReviewCard: View {
    @Environment(LearningStore.self) private var store
    let word: Word
    let onAnswer: (Rating, Double) -> Void
    @State private var shownAt = ContinuousClock.now

    var body: some View {
        if store.asksForTyping(word) {
            TypingCard(word: word, example: example, onAnswer: answer)
        } else {
            RecallCard(word: word, example: example) {
                if store.isDue(word), store.status(of: word) != .alreadyKnown {
                    RatingButtons(word: word, onRate: answer)
                } else {
                    RecallButtons { recalled in answer(recalled ? .good : .again) }
                }
            }
        }
    }

    private var example: Example? {
        store.example(for: word)
    }

    private func answer(_ rating: Rating) {
        onAnswer(rating, (ContinuousClock.now - shownAt) / .seconds(1))
    }
}
