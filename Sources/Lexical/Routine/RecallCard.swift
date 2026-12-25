import LexicalCore
import SwiftUI

/// Shows a word and keeps its meaning on the back until the learner has tried
/// to recall it.
struct RecallCard<Answers: View>: View {
    @Environment(Speaker.self) private var speaker
    let word: Word
    /// The sentence helps with a new word, but it can give the meaning away.
    let showsExampleOnFront: Bool
    @ViewBuilder let answers: Answers
    @State private var isTurned = false
    @State private var hasSeenMeaning = false

    var body: some View {
        CardScreen {
            FlipCard(isTurned: isTurned) {
                front
            } back: {
                back
            }
            .contentShape(.rect)
            .onTapGesture(perform: turn)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("flip-card")
        } buttons: {
            if hasSeenMeaning {
                answers
            } else {
                PrimaryButton("Show Meaning", action: turn)
            }
        }
        .task { speaker.speakAutomatically(word.text) }
    }

    @ViewBuilder private var front: some View {
        if showsExampleOnFront {
            VStack(alignment: .leading, spacing: 20) {
                WordHeading(word: word)
                example
            }
            .frame(maxHeight: .infinity, alignment: .top)
        } else {
            VStack(spacing: 16) {
                WordTitle(word: word, alignment: .center)
                ListenButton(word: word)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var back: some View {
        VStack(alignment: .leading, spacing: 20) {
            WordHeading(word: word)
            Text(word.meaning)
                .font(.title3)
                .foregroundStyle(Color(.ink))
            Divider()
            example
        }
    }

    @ViewBuilder private var example: some View {
        if let example = word.examples.first {
            ExampleText(example: example)
        }
    }

    private func turn() {
        isTurned.toggle()
        hasSeenMeaning = true
    }
}
