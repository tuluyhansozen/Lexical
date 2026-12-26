import LexicalCore
import SwiftUI

/// Asks for the meaning of a word before showing it, because trying to
/// remember it helps more than reading it again.
struct MeaningQuestion: View {
    @Environment(LearningStore.self) private var store
    let word: Word
    @State private var choices: [Word] = []
    @State private var chosen: Word?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let chosen {
                    Label(
                        chosen == word ? "That's right" : "Not quite. Here is the meaning.",
                        systemImage: chosen == word ? "checkmark.circle.fill" : "arrow.uturn.backward.circle.fill"
                    )
                    .font(.headline)
                    .foregroundStyle(Color(.accent))
                    WordDetails(word: word)
                        .cardSurface()
                } else {
                    WordHeading(word: word)
                    Text("What does it mean?")
                        .foregroundStyle(Color(.softInk))
                    ForEach(choices) { choice in
                        Button { chosen = choice } label: {
                            Text(choice.meaning)
                                .foregroundStyle(Color(.ink))
                                .multilineTextAlignment(.leading)
                                .cardSurface()
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("meaning-choice")
                    }
                }
            }
            .padding()
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(Color(.paper))
        .sensoryFeedback(trigger: chosen) { _, chosen in
            chosen.map { $0 == word ? .success : .error }
        }
        .onAppear {
            if choices.isEmpty { choices = store.catalog.meaningChoices(for: word).shuffled() }
        }
    }
}
