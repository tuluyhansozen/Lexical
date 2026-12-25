import LexicalCore
import SwiftUI

struct WordTitle: View {
    let word: Word
    let alignment: HorizontalAlignment

    var body: some View {
        VStack(alignment: alignment, spacing: 4) {
            Text(word.text)
                .font(.system(.largeTitle, design: .serif, weight: .semibold))
                .foregroundStyle(Color(.ink))
                .accessibilityAddTraits(.isHeader)
            Text(word.pronunciation)
                .foregroundStyle(Color(.softInk))
                .accessibilityHidden(true)
        }
    }
}
