import LexicalCore
import SwiftUI

struct LevelCheckQuestion: View {
    let text: String
    let answeredCount: Int
    let answer: (Bool) -> Void

    var body: some View {
        CardScreen {
            VStack(spacing: 32) {
                StepProgress(done: answeredCount, total: LevelCheck.questionCount)
                Text("Do you know what this word means?")
                    .font(.title3)
                    .foregroundStyle(Color(.softInk))
                    .multilineTextAlignment(.center)
                Text(text)
                    .font(.system(.largeTitle, design: .serif, weight: .semibold))
                    .foregroundStyle(Color(.ink))
                    .frame(maxWidth: .infinity, minHeight: 160)
                    .cardSurface()
                    .accessibilityIdentifier("level-check-word")
                Text("Some of these words are made up, so answer honestly.")
                    .font(.footnote)
                    .foregroundStyle(Color(.softInk))
                    .multilineTextAlignment(.center)
            }
        } buttons: {
            PrimaryButton("Yes, I Know It") { answer(true) }
            SecondaryButton("No") { answer(false) }
        }
        .sensoryFeedback(.selection, trigger: answeredCount)
    }
}
