import LexicalCore
import SwiftUI

/// One article. Every word can be tapped, and the learner's own are marked.
struct ArticleView: View {
    @Environment(LearningStore.self) private var store
    let article: Article
    @State private var tappedWord: TappedWord?
    @State private var isChecking = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(article.title)
                    .font(.largeSerifTitle)
                    .foregroundStyle(Color(.ink))
                    .accessibilityAddTraits(.isHeader)
                Text("Tap any word for its meaning. The marked ones are words you're learning.")
                    .font(.footnote)
                    .foregroundStyle(Color(.softInk))
                ForEach(Array(article.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    ArticleParagraph(text: paragraph, article: article) { open($0, in: paragraph) }
                }
                Divider()
                if store.isChecked(article) {
                    Label("You've checked these words", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Color(.accent))
                } else if !store.wordsToCheck(after: article).isEmpty {
                    Text("Do you still know the words? The check takes about a minute and counts as a review.")
                        .foregroundStyle(Color(.softInk))
                    PrimaryButton("Check My Words") { isChecking = true }
                }
                Text("Written by AI. It can contain mistakes.")
                    .font(.footnote)
                    .foregroundStyle(Color(.softInk))
            }
            .padding(20)
        }
        .background(Color(.paper))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ReportButton(article: article) }
        .sheet(item: $tappedWord) { word in
            TappedWordView(tappedWord: word)
                .handlesSaveErrors()
        }
        .fullScreenCover(isPresented: $isChecking) {
            ArticleCheck(article: article, words: store.wordsToCheck(after: article))
                .handlesSaveErrors()
        }
    }

    private func open(_ range: Range<String.Index>, in paragraph: String) {
        let written = String(paragraph[range])
        if let word = article.learningWordID(for: written).flatMap({ store.catalog[$0] }) {
            tappedWord = .learning(word)
        } else if let word = store.catalog.word(at: range, in: paragraph) {
            tappedWord = store.status(of: word) == .learning ? .learning(word) : .listed(word)
        } else {
            tappedWord = .unlisted(written)
        }
    }
}
