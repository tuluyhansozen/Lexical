import SwiftUI

struct TappedWordView: View {
    @Environment(\.dismiss) private var dismiss
    let tappedWord: TappedWord

    var body: some View {
        switch tappedWord {
        case .learning(let word):
            withCloseButton { MeaningQuestion(word: word) }
        case .listed(let word):
            withCloseButton { WordDetailView(word: word) }
        case .unlisted(let text):
            SystemDictionary(word: text)
                .ignoresSafeArea()
        }
    }

    private func withCloseButton(@ViewBuilder _ content: () -> some View) -> some View {
        NavigationStack {
            content()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "xmark") { dismiss() }
                    }
                }
        }
    }
}
