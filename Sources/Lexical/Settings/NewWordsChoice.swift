import LexicalCore
import SwiftUI

/// Lets a Premium learner choose their new words per day, and shows how much
/// review time each choice leads to.
struct NewWordsChoice: View {
    @Environment(LearningStore.self) private var store
    @Environment(Saver.self) private var saver

    var body: some View {
        Form {
            Section {
                ForEach(Limits.premiumNewWordsChoices, id: \.self) { count in
                    choice(count)
                }
            } footer: {
                Text("""
                    The review time is an estimate for a year from now. New words pause on days \
                    when reviews already fill your \(store.minutesPerDay) minutes.
                    """)
                    .foregroundStyle(Color(.softInk))
            }
            .listRowBackground(Color(.card))
        }
        .scrollContentBackground(.hidden)
        .background(Color(.paper))
        .navigationTitle("New Words per Day")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func choice(_ count: Int) -> some View {
        let isChosen = count == store.newWordsPerDay
        return Button {
            saver.save { try store.setNewWordsPerDay(count) }
        } label: {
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
}
