import LexicalCore
import SwiftUI

struct TypingResult: View {
    let word: Word
    let typed: String
    let result: TypedAnswer

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(title, systemImage: result == .wrong ? "arrow.uturn.backward" : "checkmark")
                .font(.headline)
                .foregroundStyle(Color(.accent))
            if result != .correct, !typed.isEmpty {
                Text("You typed “\(typed)”.")
                    .foregroundStyle(Color(.softInk))
            }
            WordHeading(word: word)
        }
    }

    private var title: LocalizedStringKey {
        switch result {
        case .correct: "Correct"
        case .oneLetterOff: "Almost, check the spelling"
        case .wrong: "This one comes back in a moment"
        }
    }
}
