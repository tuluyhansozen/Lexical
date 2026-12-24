import SwiftUI

struct SaveErrorHandler: ViewModifier {
    @State private var saver = Saver()

    func body(content: Content) -> some View {
        content
            .environment(saver)
            .alert("Your last step wasn't saved", isPresented: $saver.hasFailed) {
                Button("OK") {}
            } message: {
                Text("Check that your iPhone has free storage, then try that step again.")
            }
    }
}

extension View {
    /// Needed once per window or full-screen cover, because an alert can't
    /// appear underneath one.
    func handlesSaveErrors() -> some View {
        modifier(SaveErrorHandler())
    }
}
