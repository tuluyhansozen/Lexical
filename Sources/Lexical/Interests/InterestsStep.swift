import LexicalCore
import SwiftUI

/// Asks a new learner what their articles should be about.
struct InterestsStep: View {
    let onFinish: (Set<Interest>) -> Void
    @State private var chosen: Set<Interest> = []

    var body: some View {
        CardScreen {
            VStack(alignment: .leading, spacing: 12) {
                Text("What do you like to read about?")
                    .font(.largeSerifTitle)
                    .foregroundStyle(Color(.ink))
                    .accessibilityAddTraits(.isHeader)
                Text("Your articles will be about these, with the words you're learning. You can change them later.")
                    .foregroundStyle(Color(.softInk))
                    .padding(.bottom, 12)
                InterestGrid(chosen: $chosen)
            }
            .padding(.top, 20)
        } buttons: {
            PrimaryButton(missingCount > 0 ? "Choose \(missingCount) More" : "Continue") { onFinish(chosen) }
                .disabled(missingCount > 0)
        }
    }

    private var missingCount: Int { Limits.fewestInterests - chosen.count }
}
