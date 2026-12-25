import LexicalCore
import SwiftUI

struct DeleteDataSection: View {
    @Environment(LearningStore.self) private var store
    @Environment(Saver.self) private var saver
    @State private var isConfirming = false

    var body: some View {
        Section {
            Button("Delete My Data", role: .destructive) { isConfirming = true }
                .confirmationDialog("Delete all your words and progress?", isPresented: $isConfirming, titleVisibility: .visible) {
                    Button("Delete Everything", role: .destructive, action: delete)
                } message: {
                    Text("This can't be undone. The app starts again from the level check.")
                }
        }
    }

    private func delete() {
        if saver.save({ try store.deleteAllData() }) {
            Task { await Reminder.schedule(minute: nil) }
        }
    }
}
