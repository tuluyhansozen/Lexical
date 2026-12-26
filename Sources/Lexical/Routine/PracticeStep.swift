import LexicalCore
import SwiftUI

struct PracticeStep: View {
    @Environment(Saver.self) private var saver
    let routine: Routine

    var body: some View {
        if let word = routine.practiceCards.current {
            VStack(spacing: 0) {
                StepProgress(done: routine.practiceCards.finishedCount, total: routine.practiceCards.totalCount)
                    .padding(.horizontal)
                RecallCard(word: word, example: word.examples.first) {
                    RecallButtons { recalled in
                        saver.save { try routine.practice(word, recalled: recalled) }
                    }
                }
                .id(routine.cardNumber)
            }
        }
    }
}
