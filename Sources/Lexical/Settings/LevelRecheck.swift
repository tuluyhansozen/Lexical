import LexicalCore
import SwiftUI

struct LevelRecheck: View {
    @Environment(LearningStore.self) private var store
    @Environment(Saver.self) private var saver
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        LevelCheckView { rank in
            if saver.save({ try store.setLevel(rank: rank) }) { dismiss() }
        }
        .navigationTitle("Level Check")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.hidden, for: .tabBar)
    }
}
