import LexicalCore
import SwiftUI

/// Leads a new learner through the level check and the choice of interests.
struct WelcomeView: View {
    let onFinish: (_ rank: Int, _ interests: Set<Interest>) -> Void
    @State private var isChecking = false
    @State private var rank: Int?

    var body: some View {
        if let rank {
            InterestsStep { onFinish(rank, $0) }
        } else if isChecking {
            LevelCheckView { rank = $0 }
        } else {
            CardScreen {
                VStack(alignment: .leading, spacing: 20) {
                    Image(systemName: "leaf.fill")
                        .font(.largeTitle)
                        .foregroundStyle(Color(.accent))
                        .accessibilityHidden(true)
                    Text("Learn new words and still remember them months later.")
                        .font(.largeSerifTitle)
                    Text("It takes about 10 minutes a day. First, a one-minute check finds the right words for you.")
                        .font(.title3)
                        .foregroundStyle(Color(.softInk))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 80)
            } buttons: {
                PrimaryButton("Find My Level") { isChecking = true }
            }
        }
    }
}
