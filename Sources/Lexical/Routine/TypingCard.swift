import LexicalCore
import SwiftUI

/// Shows the meaning and asks the learner to type the word.
struct TypingCard: View {
    @Environment(Speaker.self) private var speaker
    let word: Word
    let example: Example?
    let onAnswer: (Rating) -> Void
    @State private var typed = ""
    /// A word that fits as well, but isn't the one to learn.
    @State private var similarWord: String?
    @State private var result: TypedAnswer?
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        CardScreen {
            VStack(alignment: .leading, spacing: 20) {
                WordMeaning(word: word)
                if let example {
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
                    if let similarWord {
                        Text("“\(similarWord)” fits too. Which other word do you know?")
                            .foregroundStyle(Color(.softInk))
                    }
                }
            }
            .cardSurface()
        } buttons: {
            if let result {
                PrimaryButton("Continue") { onAnswer(result.rating) }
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
        guard !word.isSimilar(to: typed) else {
            similarWord = typed
            typed = ""
            isFieldFocused = true
            return
        }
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
}
