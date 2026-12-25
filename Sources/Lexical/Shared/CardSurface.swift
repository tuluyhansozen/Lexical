import SwiftUI

extension View {
    func cardSurface() -> some View {
        self
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
            .background(Color(.card), in: .rect(cornerRadius: 24))
    }
}
