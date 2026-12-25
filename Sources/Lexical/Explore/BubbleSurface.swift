import SwiftUI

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

extension View {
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
