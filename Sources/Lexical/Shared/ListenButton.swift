import LexicalCore
import SwiftUI

struct ListenButton: View {
    @Environment(Speaker.self) private var speaker
    let word: Word

    var body: some View {
        Button("Listen", systemImage: "speaker.wave.2.fill") {
            speaker.speakOnRequest(word.text)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
        .controlSize(.large)
    }
}
