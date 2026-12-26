import LexicalCore
import SwiftUI

/// All interests, with the chosen ones marked.
struct InterestGrid: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @Binding var chosen: Set<Interest>

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(Interest.allCases, id: \.self) { interest in
                InterestButton(interest: interest, isChosen: chosen.contains(interest)) {
                    chosen.formSymmetricDifference([interest])
                }
            }
        }
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(spacing: 10), count: textSize.isAccessibilitySize ? 1 : 2)
    }
}
