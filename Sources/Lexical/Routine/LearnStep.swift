import LexicalCore
import SwiftUI

struct LearnStep: View {
    @Environment(LearningStore.self) private var store
    @Environment(Saver.self) private var saver
    let routine: Routine

    var body: some View {
        if let word = routine.newWord {
            VStack(spacing: 0) {
                StepProgress(done: store.newWordsAddedToday, total: Limits.newWordsPerDay)
                    .padding(.horizontal)
                NewWordCard(
                    word: word,
                    learn: { saver.save { try routine.add(word) } },
                    markAlreadyKnown: { saver.save { try routine.markAlreadyKnown(word) } },
                    skip: { saver.save { try routine.skip(word) } }
                )
                .id(word.id)
            }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Enough", action: routine.stopAddingWords)
                        .accessibilityLabel("Enough new words for today")
                }
            }
        }
    }
}
