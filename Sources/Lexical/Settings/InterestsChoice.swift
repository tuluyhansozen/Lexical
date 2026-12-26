import LexicalCore
import SwiftUI

/// Changes what the next articles are about. Saves each change, as long as
/// enough interests are chosen.
struct InterestsChoice: View {
    @Environment(LearningStore.self) private var store
    @Environment(Saver.self) private var saver
    @State private var chosen: Set<Interest> = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Your next articles will be about these. Choose at least \(Limits.fewestInterests).")
                    .foregroundStyle(hasEnough ? Color(.softInk) : Color(.ink))
                    .bold(!hasEnough)
                InterestGrid(chosen: $chosen)
            }
            .padding()
        }
        .background(Color(.paper))
        .navigationTitle("Interests")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { chosen = store.interests }
        .onChange(of: chosen) {
            guard hasEnough, chosen != store.interests else { return }
            saver.save { try store.setInterests(chosen) }
        }
    }

    private var hasEnough: Bool { chosen.count >= Limits.fewestInterests }
}
