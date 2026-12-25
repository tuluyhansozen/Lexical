import SwiftUI

/// Grows under the finger and springs back.
struct BubbleButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let isPressed = configuration.isPressed
        configuration.label
            // Only the bubble moves. Animating the label would blend its old and new text.
            .animation(isPressed ? .easeOut(duration: 0.08) : .bouncy(duration: 0.4)) { bubble in
                bubble
                    .brightness(isPressed ? 0.08 : 0)
                    .scaleEffect(isPressed && !reduceMotion ? 1.12 : 1)
            }
            .sensoryFeedback(.impact(weight: .light), trigger: isPressed) { _, isPressed in isPressed }
    }
}
