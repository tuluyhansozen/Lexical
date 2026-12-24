import LexicalCore
import SwiftUI

/// An example sentence that highlights the word or leaves a gap for it.
struct ExampleText: View {
    let example: Example
    var hidesWord = false

    var body: some View {
        Text(sentence)
            .font(.system(.title3, design: .serif))
            .foregroundStyle(Color(.ink))
            .accessibilityLabel(hidesWord ? spokenGap : example.text)
    }

    private var sentence: AttributedString {
        let parts = example.parts
        var word = AttributedString(hidesWord ? "\(parts.word.prefix(1))_____" : parts.word)
        word.font = .system(.title3, design: .serif, weight: .bold)
        word.foregroundColor = Color(.accent)
        return AttributedString(parts.before) + word + AttributedString(parts.after)
    }

    private var spokenGap: String {
        let parts = example.parts
        return "\(parts.before)blank, starting with \(parts.word.prefix(1)),\(parts.after)"
    }
}
