import LexicalCore
import SwiftUI

/// Shows a word and keeps its meaning covered until the learner has tried to
/// recall it.
struct RecallCard<Answers: View>: View {
    @Environment(Speaker.self) private var speaker
    let word: Word
    @ViewBuilder let answers: Answers
    @State private var isMeaningShown = false

    var body: some View {
        CardScreen {
            VStack(alignment: .leading, spacing: 20) {
                WordHeading(word: word)
                if let example = word.examples.first {
                    ExampleText(example: example)
                }
                if isMeaningShown {
                    Divider()
                    Text(word.meaning)
                        .font(.title3)
                        .foregroundStyle(Color(.ink))
                }
            }
            .cardSurface()
        } buttons: {
            if isMeaningShown {
                answers
            } else {
                PrimaryButton("Show Meaning") { isMeaningShown = true }
            }
        }
        .task { speaker.speakAutomatically(word.text) }
    }
}
