import SwiftUI

extension View {
    /// Replaces the gray background of a list or form.
    func paperListBackground() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Color(.paper))
    }
}
