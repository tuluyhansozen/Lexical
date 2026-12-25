import LexicalCore
import SwiftUI

/// The word with its pronunciation and a button that reads it aloud.
struct WordHeading: View {
    @Environment(Speaker.self) private var speaker
    let word: Word

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(word.text)
                    .font(.system(.largeTitle, design: .serif, weight: .semibold))
                    .foregroundStyle(Color(.ink))
                    .accessibilityAddTraits(.isHeader)
                Text(word.pronunciation)
                    .foregroundStyle(Color(.softInk))
                    .accessibilityHidden(true)
            }
            Spacer()
            Button("Listen", systemImage: "speaker.wave.2.fill") {
                speaker.speakOnRequest(word.text)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .controlSize(.large)
        }
    }
}
