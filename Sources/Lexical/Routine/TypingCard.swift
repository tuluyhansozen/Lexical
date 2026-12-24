import LexicalCore
import SwiftUI

/// Shows the meaning and asks the learner to type the word.
struct TypingCard: View {
    @Environment(Speaker.self) private var speaker
    let word: Word
    let onAnswer: (Rating) -> Void
    @State private var typed = ""
    @State private var result: TypedAnswer?
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        CardScreen {
            VStack(alignment: .leading, spacing: 20) {
                Text(word.meaning)
                    .font(.title3)
                    .foregroundStyle(Color(.ink))
                if let example = word.examples.first {
                    ExampleText(example: example, hidesWord: result == nil)
                }
                Divider()
                if let result {
                    TypingResult(word: word, typed: typed, result: result)
                } else {
                    TextField("Type the word", text: $typed)
                        .font(.system(.title, design: .serif))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .focused($isFieldFocused)
                        .onSubmit(check)
                }
            }
            .cardSurface()
        } buttons: {
            if let result {
                PrimaryButton("Continue") { onAnswer(rating(for: result)) }
            } else {
                HStack(spacing: 12) {
                    SecondaryButton("I Don't Know", action: giveUp)
                    PrimaryButton("Check", action: check)
                        .disabled(typed.isEmpty)
                }
            }
        }
        .onAppear { isFieldFocused = true }
    }

    private func check() {
        guard !typed.isEmpty else { return }
        show(TypedAnswer(typed, for: word))
    }

    private func giveUp() {
        typed = ""
        show(.wrong)
    }

    private func show(_ answer: TypedAnswer) {
        result = answer
        isFieldFocused = false
        speaker.speakAutomatically(word.text)
    }

    private func rating(for result: TypedAnswer) -> Rating {
        switch result {
        case .correct: .good
        case .oneLetterOff: .hard
        case .wrong: .again
        }
    }
}
