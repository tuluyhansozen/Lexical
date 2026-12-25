import LexicalCore
import SwiftUI

struct ReviewStep: View {
    @Environment(Saver.self) private var saver
    let routine: Routine

    var body: some View {
        if let word = routine.reviewCards.current {
            VStack(spacing: 0) {
                StepProgress(done: routine.reviewCards.finishedCount, total: routine.reviewCards.totalCount)
                    .padding(.horizontal)
                ReviewCard(word: word) { rating, seconds in
                    saver.save { try routine.review(word, rating: rating, seconds: seconds) }
                }
                .id(routine.cardNumber)
            }
        }
    }
}
