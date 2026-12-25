import LexicalCore
import SwiftUI

struct LearningProgressView: View {
    @Environment(LearningStore.self) private var store

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    HStack(spacing: 12) {
                        CountTile(status: .learning)
                        CountTile(status: .known)
                        CountTile(status: .alreadyKnown)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    LongTermRecallCard(share: store.longTermRecall)
                    DayChart(title: "Reviews in the last 14 days", days: store.reviewHistory(dayCount: 14))
                    DayChart(title: "Due in the next 7 days", days: store.upcomingReviews(dayCount: 7))
                }
                .padding()
            }
            .background(Color(.paper))
            .navigationTitle("Progress")
        }
    }
}
