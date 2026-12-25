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

/// One word of the family. A checkmark marks the words the learner has added.
struct WordBubble: View {
    @Environment(LearningStore.self) private var store
    let word: Word

    var body: some View {
        let status = store.status(of: word)
        NavigationLink(value: word) {
            Text(word.text)
                .font(.footnote.weight(.medium))
                .minimumScaleFactor(0.7)
                .bubble(color: Color(.buttonFill))
                .overlay(alignment: .topTrailing) {
                    if status == .learning || status == .known {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 22, weight: .semibold))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color(.accent), Color(.card))
                    }
                }
        }
        .buttonStyle(BubbleButtonStyle())
        .accessibilityValue(status?.title ?? "")
        .accessibilityIdentifier("word-bubble")
    }
}

/// Grows under the finger and springs back.
private struct BubbleButtonStyle: ButtonStyle {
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

/// A glossy ball: lighter towards the bottom, with a bright rim and a soft shadow.
private struct BubbleSurface: View {
    let color: Color

    var body: some View {
        Circle()
            .fill(color)
            .overlay {
                Circle().fill(
                    LinearGradient(
                        stops: [
                            .init(color: .white.opacity(0.12), location: 0),
                            .init(color: .clear, location: 0.25),
                            .init(color: .clear, location: 0.6),
                            .init(color: .white.opacity(0.4), location: 1)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .overlay {
                Circle()
                    .strokeBorder(.white.opacity(0.55), lineWidth: 3)
                    .blur(radius: 2)
                    .clipShape(.circle)
            }
            .shadow(color: .black.opacity(0.18), radius: 6, y: 4)
    }
}

private extension View {
    /// White text in a bubble.
    func bubble(color: Color, lineLimit: Int = 1) -> some View {
        self
            .lineLimit(lineLimit)
            .multilineTextAlignment(.center)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { BubbleSurface(color: color) }
            .contentShape(.circle)
    }
}
