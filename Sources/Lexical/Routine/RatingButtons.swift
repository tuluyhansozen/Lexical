import LexicalCore
import SwiftUI

/// The four ratings, each with the time until the word comes back.
struct RatingButtons: View {
    @Environment(LearningStore.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let word: Word
    let onRate: (Rating) -> Void

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(spacing: 8), count: columnCount), spacing: 8) {
            ForEach(Rating.allCases, id: \.self) { rating in
                Button {
                    onRate(rating)
                } label: {
                    VStack(spacing: 2) {
                        Text(rating.title)
                            .bold()
                        if let days = store.daysUntilReview(of: word, rating: rating) {
                            Text("^[\(days) day](inflect: true)")
                                .font(.caption)
                        }
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.roundedRectangle(radius: 16))
                .accessibilityIdentifier("rating-\(rating.title)")
            }
        }
    }

    private var columnCount: Int {
        dynamicTypeSize.isAccessibilitySize ? 2 : 4
    }
}
