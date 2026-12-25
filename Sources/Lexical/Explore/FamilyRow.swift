import LexicalCore
import SwiftUI

struct FamilyRow: View {
    @Environment(LearningStore.self) private var store
    let family: WordFamily

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(family.root)
                    .font(.system(.title2, design: .serif, weight: .semibold))
                    .foregroundStyle(Color(.ink))
                Text("means “\(family.meaning)”")
                    .foregroundStyle(Color(.softInk))
                Text(store.catalog.words(in: family).map(\.text), format: .list(type: .and, width: .narrow))
                    .font(.subheadline)
                    .foregroundStyle(Color(.softInk))
            }
            Spacer()
            Image(systemName: "chevron.right")
                .foregroundStyle(Color(.softInk))
                .accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 14)
        .contentShape(.rect)
    }
}
