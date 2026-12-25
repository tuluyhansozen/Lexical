import LexicalCore
import SwiftUI

/// The words of one family, each of which can be opened and added.
struct FamilyView: View {
    @Environment(LearningStore.self) private var store
    let family: WordFamily

    var body: some View {
        List {
            Section {
                ForEach(store.catalog.words(in: family)) { WordRow(word: $0, showsStatus: true) }
            } header: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(family.root)
                        .font(.system(.largeTitle, design: .serif, weight: .semibold))
                        .foregroundStyle(Color(.ink))
                    Text("means “\(family.meaning)”")
                        .font(.title3)
                        .foregroundStyle(Color(.softInk))
                }
                .textCase(nil)
                .padding(.bottom, 12)
                .accessibilityElement(children: .combine)
            } footer: {
                Text("Similar words are easy to mix up, so you can add one from each family a day.")
                    .foregroundStyle(Color(.softInk))
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color(.paper))
        .navigationBarTitleDisplayMode(.inline)
    }
}
