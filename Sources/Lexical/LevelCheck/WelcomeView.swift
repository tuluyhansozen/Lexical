import SwiftUI

struct WelcomeView: View {
    let onFinish: (Int) -> Void
    @State private var isChecking = false

    var body: some View {
        if isChecking {
            LevelCheckView(onFinish: onFinish)
        } else {
            CardScreen {
                VStack(alignment: .leading, spacing: 20) {
                    Image(systemName: "leaf.fill")
                        .font(.largeTitle)
                        .foregroundStyle(Color(.accent))
                        .accessibilityHidden(true)
                    Text("Learn new words and still remember them months later.")
                        .font(.system(.largeTitle, design: .serif, weight: .semibold))
                    Text("It takes about 10 minutes a day. First, a one-minute check finds the right words for you.")
                        .font(.title3)
                        .foregroundStyle(Color(.softInk))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 80)
            } buttons: {
                PrimaryButton("Find My Level") { isChecking = true }
            }
        }
    }
}
