import LexicalCore
import SwiftUI

struct DayDone: View {
    @Environment(LearningStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .font(.largeTitle)
                .foregroundStyle(Color(.accent))
                .accessibilityHidden(true)
            Text("Done for today")
                .font(.system(.title, design: .serif, weight: .semibold))
                .foregroundStyle(Color(.ink))
            Text("^[\(store.dueTomorrow) word](inflect: true) to review tomorrow")
                .foregroundStyle(Color(.softInk))
        }
        .cardSurface()
    }
}
