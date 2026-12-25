import LexicalCore
import SwiftUI

/// The word's level, its status and its next review.
struct WordFacts: View {
    @Environment(LearningStore.self) private var store
    let word: Word

    var body: some View {
        VStack(spacing: 12) {
            LabeledContent("Level", value: word.level)
            if let status = store.status(of: word) {
                LabeledContent("Status", value: status.title)
            }
            if let day = store.nextReview(of: word) {
                LabeledContent("Next review") {
                    if day <= store.today {
                        Text("Today")
                    } else {
                        Text(day, format: .dateTime.day().month(.wide))
                    }
                }
            } else if store.needsPractice(word) {
                LabeledContent("Next review", value: "After today's practice")
            }
        }
        .foregroundStyle(Color(.ink))
    }
}
