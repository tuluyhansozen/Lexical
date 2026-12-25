import SwiftUI

struct StepProgress: View {
    let done: Int
    let total: Int

    var body: some View {
        ProgressView(value: Double(done), total: Double(max(total, 1)))
            .accessibilityLabel("Progress")
            .accessibilityValue("\(done) of \(total)")
    }
}
