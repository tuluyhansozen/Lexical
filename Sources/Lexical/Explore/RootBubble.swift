import LexicalCore
import SwiftUI

/// The coral bubble in the middle of the matrix. A tap switches between the
/// root and its meaning.
struct RootBubble: View {
    let family: WordFamily
    @State private var showsMeaning = false

    var body: some View {
        Button {
            showsMeaning.toggle()
        } label: {
            VStack(spacing: 0) {
                Text(showsMeaning ? family.meaning : family.root)
                    .font(.title3.bold())
                    .minimumScaleFactor(0.6)
                Text(showsMeaning ? "meaning" : "root")
                    .font(.footnote.weight(.semibold))
            }
            // Otherwise the old and the new text blend for a moment.
            .transaction { $0.animation = nil }
            .bubble(color: Color(.coral), lineLimit: 2)
        }
        .buttonStyle(BubbleButtonStyle())
        // The line above the matrix already reads out the root and its meaning.
        .accessibilityHidden(true)
    }
}
