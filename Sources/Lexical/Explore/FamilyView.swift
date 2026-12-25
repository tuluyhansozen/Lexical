import LexicalCore
import SwiftUI

/// One word family, each word of which can be opened and added.
struct FamilyView: View {
    let family: WordFamily

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                WordMatrix(family: family)
                Text("Similar words are easy to mix up, so you can add one from each family a day.")
                    .font(.footnote)
                    .foregroundStyle(Color(.softInk))
            }
            .padding()
        }
        .background(Color(.paper))
        .navigationTitle(family.root)
        .navigationBarTitleDisplayMode(.inline)
    }
}
