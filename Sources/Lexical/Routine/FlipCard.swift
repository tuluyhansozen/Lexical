import SwiftUI

/// A card with two sides that turns over when `isTurned` changes in the
/// `cardTurn` animation. It fades instead when the learner has turned on
/// Reduce Motion.
///
/// The back sets the size of the card, so it needs at least as much content
/// as the front.
struct FlipCard<Front: View, Back: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isTurned: Bool
    @ViewBuilder let front: Front
    @ViewBuilder let back: Back

    var body: some View {
        side(back, isUp: isTurned, degrees: isTurned ? 0 : -180)
            .overlay {
                side(front, isUp: !isTurned, degrees: isTurned ? 180 : 0)
            }
    }

    private func side(_ content: some View, isUp: Bool, degrees: Double) -> some View {
        content
            // Set inside the turn, because VoiceOver still finds the content
            // when it is hidden from the outside.
            .accessibilityHidden(!isUp)
            .cardSurface()
            .modifier(CardTurn(degrees: reduceMotion ? 0 : degrees))
            .opacity(reduceMotion && !isUp ? 0 : 1)
            .allowsHitTesting(isUp)
    }
}

extension Animation {
    static let cardTurn = Animation.smooth(duration: 0.45)
}

/// Turns one side of a card and hides it while it faces away.
private struct CardTurn: ViewModifier, Animatable {
    var degrees: Double

    nonisolated var animatableData: Double {
        get { degrees }
        set { degrees = newValue }
    }

    func body(content: Content) -> some View {
        ZStack {
            if abs(degrees) < 90 {
                content.transition(.identity)
            } else {
                content.hidden().transition(.identity)
            }
        }
        .rotation3DEffect(.degrees(degrees), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
    }
}
