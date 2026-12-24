import LexicalCore
import SwiftUI

struct LevelCheckResult: View {
    @Environment(LearningStore.self) private var store
    let rank: Int
    let onFinish: (Int) -> Void

    var body: some View {
        CardScreen {
            VStack(alignment: .leading, spacing: 24) {
                Text("You'll start with words like these")
                    .font(.system(.largeTitle, design: .serif, weight: .semibold))
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(store.previewWords(from: rank)) { word in
                        Text(word.text)
                            .font(.system(.title2, design: .serif))
                    }
                }
                .cardSurface()
                Text("The level adjusts as you mark words as known or forget them.")
                    .foregroundStyle(Color(.softInk))
            }
            .foregroundStyle(Color(.ink))
            .padding(.top, 40)
        } buttons: {
            PrimaryButton("Continue") { onFinish(rank) }
        }
    }
}
