import LexicalCore
import SwiftUI

/// What is waiting today, and the button that starts it.
struct TodayPlan: View {
    @Environment(LearningStore.self) private var store
    let start: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            TodayPlanRow(count: store.todaysReviews.count, title: "to review", systemImage: "arrow.clockwise")
            let practiceCount = store.wordsToPractice.count
            if practiceCount > 0 {
                TodayPlanRow(count: practiceCount, title: "to practice", systemImage: "repeat")
            }
            TodayPlanRow(count: store.newWords.count, title: "new", systemImage: "sparkles")
            if store.areNewWordsPaused {
                Text("New words are paused, because today's reviews fill your \(store.minutesPerDay) minutes.")
                    .font(.footnote)
                    .foregroundStyle(Color(.softInk))
            }
            PrimaryButton("Start", action: start)
        }
        .cardSurface()
    }
}
