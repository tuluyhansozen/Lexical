import LexicalCore
import SwiftUI

/// Everything the word list says about a word.
struct WordDetails: View {
    let word: Word

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            WordHeading(word: word)
            WordMeaning(word: word)
            ForEach(word.examples, id: \.self) { example in
                ExampleText(example: example)
            }
        }
    }
}
