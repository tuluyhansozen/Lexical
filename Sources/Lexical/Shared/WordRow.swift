import LexicalCore
import SwiftUI

/// A word in a list, with its meaning. Opens the word.
struct WordRow: View {
    @Environment(LearningStore.self) private var store
    let word: Word
    var showsStatus = false

    var body: some View {
        NavigationLink(value: word) {
            VStack(alignment: .leading, spacing: 4) {
                Text(word.text)
                    .font(.system(.headline, design: .serif))
                    .foregroundStyle(Color(.ink))
                Text(word.meaning)
                    .font(.subheadline)
                    .foregroundStyle(Color(.softInk))
                    .lineLimit(1)
                if showsStatus, let status = store.status(of: word) {
                    Text(status.title)
                        .font(.caption)
                        .foregroundStyle(Color(.accent))
                }
            }
        }
        .listRowBackground(Color(.card))
        .accessibilityIdentifier("word-row")
    }
}
