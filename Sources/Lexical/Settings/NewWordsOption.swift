import LexicalCore
import SwiftUI

/// One number of new words per day that a Premium learner can choose.
struct NewWordsOption: View {
    @Environment(LearningStore.self) private var store
    @Environment(Saver.self) private var saver
    let count: Int

    var body: some View {
        Button(action: choose) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(count) words")
                        .foregroundStyle(Color(.ink))
                    Text("About \(store.reviewMinutes(forNewWordsPerDay: count)) minutes of reviews a day")
                        .font(.subheadline)
                        .foregroundStyle(Color(.softInk))
                }
                Spacer()
                if isChosen {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color(.accent))
                        .accessibilityHidden(true)
                }
            }
        }
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private var isChosen: Bool { count == store.newWordsPerDay }

    private func choose() {
        saver.save { try store.setNewWordsPerDay(count) }
    }
}
