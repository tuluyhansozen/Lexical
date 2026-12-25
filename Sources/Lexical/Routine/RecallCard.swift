import LexicalCore
import SwiftUI

/// Shows a sentence with a gap. The word, its meaning and the answers are on the
/// back, so the learner tries to recall the word first.
struct RecallCard<Answers: View>: View {
    @Environment(Speaker.self) private var speaker
    let word: Word
    /// Leaves a gap for the word on the front. Without it the front shows the meaning.
    let example: Example?
    @ViewBuilder let answers: Answers
    @State private var isTurned = false
    /// Off while the card is still turning.
    @State private var showsAnswers = false
    @State private var hasSeenWord = false

    var body: some View {
        CardScreen {
            FlipCard(isTurned: isTurned) {
                front
                    .frame(maxHeight: .infinity)
            } back: {
                back
            }
            .contentShape(.rect)
            .onTapGesture(perform: turn)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("flip-card")
        } buttons: {
            if showsAnswers {
                answers
            } else {
                PrimaryButton("Show Word", action: turn)
                    .disabled(isTurned)
            }
        }
    }

    @ViewBuilder private var front: some View {
        if let example {
            ExampleText(example: example, hidesWord: true)
        } else {
            WordMeaning(word: word)
        }
    }

    private var back: some View {
        VStack(alignment: .leading, spacing: 20) {
            WordHeading(word: word)
            WordMeaning(word: word)
            if let example {
                Divider()
                ExampleText(example: example)
            }
        }
    }

    private func turn() {
        showsAnswers = false
        withAnimation(.cardTurn) {
            isTurned.toggle()
        } completion: {
            showsAnswers = isTurned
        }
        guard !hasSeenWord else { return }
        hasSeenWord = true
        speaker.speakAutomatically(word.text)
    }
}
