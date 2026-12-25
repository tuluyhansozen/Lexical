import LexicalCore
import SwiftUI

struct FinishView: View {
    @Environment(LearningStore.self) private var store
    let close: () -> Void

    var body: some View {
        CardScreen {
            VStack(alignment: .leading, spacing: 24) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(Color(.accent))
                    .accessibilityHidden(true)
                Text("That's it for today")
                    .font(.system(.largeTitle, design: .serif, weight: .semibold))
                    .foregroundStyle(Color(.ink))
                VStack(spacing: 16) {
                    LabeledContent("Learning", value: store.count(of: .learning), format: .number)
                    LabeledContent("Known", value: store.count(of: .known), format: .number)
                    LabeledContent("To review tomorrow", value: store.dueTomorrow, format: .number)
                }
                .font(.title3)
                .foregroundStyle(Color(.ink))
                .cardSurface()
            }
            .padding(.top, 20)
        } buttons: {
            PrimaryButton("Done", action: close)
        }
    }
}
