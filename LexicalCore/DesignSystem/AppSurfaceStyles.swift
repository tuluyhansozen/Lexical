import SwiftUI

private struct AppCardSurfaceModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Color.uiSurface)
            .clipShape(RoundedRectangle(cornerRadius: LayoutTokens.cardRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: LayoutTokens.cardRadius, style: .continuous)
                    .stroke(Color.cardBorder, lineWidth: 1)
            )
            .shadow(
                color: Color.black.opacity(LayoutTokens.cardShadow.colorOpacity),
                radius: LayoutTokens.cardShadow.radius,
                x: LayoutTokens.cardShadow.x,
                y: LayoutTokens.cardShadow.y
            )
    }
}

public extension View {
    func appCardSurface() -> some View {
        modifier(AppCardSurfaceModifier())
    }
}
