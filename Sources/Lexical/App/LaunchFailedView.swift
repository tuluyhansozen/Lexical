import SwiftUI

struct LaunchFailedView: View {
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Your words can't be opened", systemImage: "exclamationmark.triangle")
        } description: {
            Text("Nothing has been deleted. Check that your iPhone has free storage, then try again.")
        } actions: {
            Button("Try Again", action: retry)
                .buttonStyle(.borderedProminent)
        }
    }
}
