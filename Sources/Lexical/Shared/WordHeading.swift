import LexicalCore
import SwiftUI

/// The word with its pronunciation and a button that reads it aloud.
struct WordHeading: View {
    let word: Word

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            WordTitle(word: word, alignment: .leading)
            Spacer()
            ListenButton(word: word)
        }
    }
}
