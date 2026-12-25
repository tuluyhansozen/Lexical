import SwiftUI

struct CardSurface: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
            .foregroundStyle(Color(.ink), Color(.softInk))
            .background(Color(.card), in: .rect(cornerRadius: 24))
    }
}

extension View {
    func cardSurface() -> some View {
        modifier(CardSurface())
    }
}
