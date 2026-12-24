import LexicalCore
import SwiftUI

struct NewWordCard: View {
    @Environment(Speaker.self) private var speaker
    let word: Word
    let learn: () -> Void
    let markAlreadyKnown: () -> Void
    let skip: () -> Void

    var body: some View {
        CardScreen {
            WordDetails(word: word)
                .cardSurface()
        } buttons: {
            PrimaryButton("Learn This Word", action: learn)
            HStack(spacing: 12) {
                SecondaryButton("I Know It", action: markAlreadyKnown)
                SecondaryButton("Skip", action: skip)
            }
        }
        .task { speaker.speakAutomatically(word.text) }
    }
}
