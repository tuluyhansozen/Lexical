import SwiftUI

/// A scrolling card with its buttons always in reach at the bottom.
struct CardScreen<Content: View, Buttons: View>: View {
    @ViewBuilder let content: Content
    @ViewBuilder let buttons: Buttons

    var body: some View {
        ScrollView {
            content
                .padding()
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaBar(edge: .bottom) {
            VStack(spacing: 12) {
                buttons
            }
            .padding()
            // Larger buttons would leave no room for the card.
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .background(Color(.paper))
    }
}
