import LexicalCore
import SwiftUI

struct WordMeaning: View {
    let word: Word

    var body: some View {
        Text(word.meaning)
            .font(.title3)
            .foregroundStyle(Color(.ink))
    }
}
