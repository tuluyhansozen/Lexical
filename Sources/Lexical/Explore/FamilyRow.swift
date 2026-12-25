import LexicalCore
import SwiftUI

struct FamilyRow: View {
    @Environment(LearningStore.self) private var store
    let family: WordFamily
    let isLocked: Bool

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
                    .lineLimit(1)
            }
            if isLocked {
                Spacer()
                Image(systemName: "lock.fill")
                    .foregroundStyle(Color(.softInk))
                    .accessibilityLabel("Locked")
            }
        }
        .padding(.vertical, 4)
    }
}
