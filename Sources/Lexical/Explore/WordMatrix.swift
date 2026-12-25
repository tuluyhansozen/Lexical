import LexicalCore
import SwiftUI

/// A word family drawn as bubbles: the root in the middle, and its words
/// around it. Each word opens when tapped.
struct WordMatrix: View {
    @Environment(LearningStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let family: WordFamily

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("“\(family.root)” means “\(family.meaning)”")
                .font(.title3)
                .foregroundStyle(Color(.softInk))
                .accessibilityIdentifier("family-meaning")
            if dynamicTypeSize.isAccessibilitySize {
                // Text this large doesn't fit into bubbles.
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(words) { WordRow(word: $0, showsStatus: true) }
                }
                .multilineTextAlignment(.leading)
                .cardSurface()
            } else {
                bubbles
                    .frame(maxWidth: 480)
                    .frame(maxWidth: .infinity)
            }
        }
        .background { InstantTouches() }
    }

    private var words: [Word] {
        store.catalog.words(in: family)
    }

    private var bubbles: some View {
        Color.clear
            .aspectRatio(1 / MatrixSlot.height, contentMode: .fit)
            .overlay {
                GeometryReader { geometry in
                    let width = geometry.size.width
                    let center = CGPoint(x: width / 2, y: geometry.size.height / 2)
                    let places = MatrixSlot.places(for: words)

                    ForEach(places, id: \.word.id) { place in
                        MatrixLine(from: center, to: place.slot.center(in: geometry.size))
                    }
                    RootBubble(family: family)
                        .frame(width: width * MatrixSlot.rootDiameter, height: width * MatrixSlot.rootDiameter)
                        .position(center)
                    ForEach(places, id: \.word.id) { place in
                        WordBubble(word: place.word)
                            .frame(width: width * place.slot.diameter, height: width * place.slot.diameter)
                            .position(place.slot.center(in: geometry.size))
                    }
                }
            }
    }
}

/// The faint line between the root and one of its words.
private struct MatrixLine: View {
    let from: CGPoint
    let to: CGPoint

    var body: some View {
        Path { path in
            path.move(to: from)
            path.addLine(to: to)
        }
        .stroke(Color(.softInk).opacity(0.3), lineWidth: 1.5)
        .accessibilityHidden(true)
    }
}
