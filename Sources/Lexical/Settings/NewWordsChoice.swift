import LexicalCore
import SwiftUI

/// Lets a Premium learner choose their new words per day, and shows how much
/// review time each choice leads to.
struct NewWordsChoice: View {
    @Environment(LearningStore.self) private var store

    var body: some View {
        Form {
            Section {
                ForEach(Limits.premiumNewWordsChoices, id: \.self) { count in
                    NewWordsOption(count: count)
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
}
