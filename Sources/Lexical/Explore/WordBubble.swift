import LexicalCore
import SwiftUI

/// One word of the family. A checkmark marks the words the learner has added.
struct WordBubble: View {
    @Environment(LearningStore.self) private var store
    let word: Word

    var body: some View {
        let status = store.status(of: word)
        NavigationLink(value: word) {
            Text(word.text)
                .font(.footnote.weight(.medium))
                .minimumScaleFactor(0.7)
                .bubble(color: Color(.buttonFill))
                .overlay(alignment: .topTrailing) {
                    if status == .learning || status == .known {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 22, weight: .semibold))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color(.accent), Color(.card))
                    }
                }
        }
        .buttonStyle(BubbleButtonStyle())
        .accessibilityValue(status?.title ?? "")
        .accessibilityIdentifier("word-bubble")
    }
}
