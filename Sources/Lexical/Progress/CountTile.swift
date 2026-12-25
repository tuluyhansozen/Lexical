import LexicalCore
import SwiftUI

struct CountTile: View {
    @Environment(LearningStore.self) private var store
    let status: WordStatus

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(store.count(of: status), format: .number)
                .font(.system(.title, design: .serif, weight: .semibold))
                .foregroundStyle(Color(.ink))
            Text(status.title)
                .font(.footnote)
                .foregroundStyle(Color(.softInk))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding()
        .background(Color(.card), in: .rect(cornerRadius: 20))
        .accessibilityElement(children: .combine)
    }
}
