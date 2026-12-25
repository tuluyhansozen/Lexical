import LexicalCore
import SwiftUI

/// Shows a meaning and keeps its word on the back until the learner has tried
/// to recall it.
struct RecallCard<Answers: View>: View {
    @Environment(Speaker.self) private var speaker
    let word: Word
    @ViewBuilder let answers: Answers
    @State private var isTurned = false
    @State private var hasSeenWord = false

    var body: some View {
        CardScreen {
            FlipCard(isTurned: isTurned) {
                clue(hidesWord: true)
                    .frame(maxHeight: .infinity, alignment: .top)
            } back: {
                VStack(alignment: .leading, spacing: 20) {
                    WordHeading(word: word)
                    clue(hidesWord: false)
                }
            }
            .contentShape(.rect)
            .onTapGesture(perform: turn)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("flip-card")
        } buttons: {
            if hasSeenWord {
                answers
            } else {
                PrimaryButton("Show Word", action: turn)
            }
        }
    }

    private func clue(hidesWord: Bool) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(word.meaning)
                .font(.title3)
                .foregroundStyle(Color(.ink))
            if let example = word.examples.first {
                Divider()
                ExampleText(example: example, hidesWord: hidesWord)
            }
        }
    }

    private func turn() {
        isTurned.toggle()
        guard !hasSeenWord else { return }
        hasSeenWord = true
        speaker.speakAutomatically(word.text)
    }
}
