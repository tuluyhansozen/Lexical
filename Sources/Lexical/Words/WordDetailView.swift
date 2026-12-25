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
                let reason = store.reasonNotToAdd(word)
                PrimaryButton("Learn This Word") {
                    saver.save { try store.add(word) }
                }
                .disabled(reason != nil)
                if let reason {
                    Text(explanation(of: reason))
                        .font(.footnote)
                        .foregroundStyle(Color(.softInk))
                }
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }

    private func explanation(of reason: LearningError) -> LocalizedStringKey {
        switch reason {
        case .dailyLimitReached:
            "You've added today's \(store.newWordsPerDay) new words. You can add this one tomorrow."
        case .familyLimitReached:
            "You've added a word from this family today. Similar words are easy to mix up, so add this one tomorrow."
        }
    }
}
