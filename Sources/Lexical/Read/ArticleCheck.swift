import LexicalCore
import SwiftUI

/// The recall check after an article: each of its words once, in the sentence
/// from the article.
struct ArticleCheck: View {
    @Environment(LearningStore.self) private var store
    @Environment(Saver.self) private var saver
    @Environment(\.dismiss) private var dismiss
    let article: Article
    @State private var cards: CardQueue
    @State private var recalledCount = 0

    init(article: Article, words: [Word]) {
        self.article = article
        _cards = State(initialValue: CardQueue(words))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(.paper).ignoresSafeArea()
                if let word = cards.current {
                    VStack(spacing: 0) {
                        StepProgress(done: cards.finishedCount, total: cards.totalCount)
                            .padding(.horizontal)
                        ArticleCheckCard(word: word, example: article.example(ofWordWithID: word.id)) { rating, seconds in
                            answer(word, rating, seconds)
                        }
                        .id(word.id)
                    }
                } else {
                    result
                }
            }
            .navigationTitle(cards.current == nil ? "" : "Check")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if cards.current != nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close", systemImage: "xmark") { dismiss() }
                    }
                }
            }
        }
        .sensoryFeedback(.success, trigger: cards.current == nil)
    }

    private var result: some View {
        CardScreen {
            VStack(alignment: .leading, spacing: 16) {
                Text("You remembered \(recalledCount) of \(cards.totalCount) words")
                    .font(.largeSerifTitle)
                    .foregroundStyle(Color(.ink))
                Text("Their next reviews are planned to match your answers.")
                    .foregroundStyle(Color(.softInk))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 20)
        } buttons: {
            PrimaryButton("Done") { dismiss() }
        }
    }

    private func answer(_ word: Word, _ rating: Rating, _ seconds: Double) {
        let isLast = cards.finishedCount == cards.totalCount - 1
        saver.save {
            try store.reviewAfterReading(word, rating: rating, seconds: seconds)
            if isLast { try store.finishCheck(of: article) }
            if rating != .again { recalledCount += 1 }
            cards.finishCurrent()
        }
    }
}
