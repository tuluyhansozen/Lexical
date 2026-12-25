import SwiftUI

struct RecallButtons: View {
    let onAnswer: (Bool) -> Void

    var body: some View {
        HStack(spacing: 12) {
            SecondaryButton("Forgot") { onAnswer(false) }
            PrimaryButton("Got It") { onAnswer(true) }
        }
    }
}
