import LexicalCore
import SwiftUI

/// The word with its kind, its pronunciation and a button that reads it aloud.
struct WordHeading: View {
    @Environment(Speaker.self) private var speaker
    let word: Word

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(word.text)
                    .font(.largeSerifTitle)
                    .foregroundStyle(Color(.ink))
                    .accessibilityAddTraits(.isHeader)
                Text("\(Text(word.type.rawValue).italic())  \(word.pronunciation)")
                    .foregroundStyle(Color(.softInk))
                    .accessibilityLabel(word.type.rawValue)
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
