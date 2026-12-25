import LexicalCore
import SwiftUI

struct WordDetailView: View {
    @Environment(LearningStore.self) private var store
    @Environment(Saver.self) private var saver
    let word: Word
    @State private var isConfirmingRemoval = false

    var body: some View {
        CardScreen {
            VStack(spacing: 16) {
                WordDetails(word: word)
                    .cardSurface()
                WordFacts(word: word)
                    .cardSurface()
            }
        } buttons: {
            switch store.status(of: word) {
            case .learning, .known:
                SecondaryButton("Remove from My Words") { isConfirmingRemoval = true }
                    .confirmationDialog("Remove “\(word.text)”?", isPresented: $isConfirmingRemoval, titleVisibility: .visible) {
                        Button("Remove", role: .destructive) {
                            saver.save { try store.skip(word) }
                        }
                    } message: {
                        Text("Its reviews stop. If you add it again later, it starts from the beginning.")
                    }
            case .alreadyKnown, .skipped, nil:
                PrimaryButton("Learn This Word") {
                    saver.save { try store.add(word) }
                }
                .disabled(store.newWordsLeft == 0)
                if store.newWordsLeft == 0 {
                    Text("You've added today's \(Limits.newWordsPerDay) new words. You can add this one tomorrow.")
                        .font(.footnote)
                        .foregroundStyle(Color(.softInk))
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
