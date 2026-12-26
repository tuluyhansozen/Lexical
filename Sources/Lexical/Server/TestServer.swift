#if DEBUG
import Foundation
import LexicalCore

/// Stands in for the server in automated tests. Its articles are made of the
/// example sentences of the learner's words.
final class TestServer: ArticleServer {
    private(set) var isSignedIn: Bool
    private let now: () -> Date

    init(isSignedIn: Bool, now: @escaping () -> Date) {
        self.isSignedIn = isSignedIn
        self.now = now
    }

    func signIn(appleToken: String, nonce: String) async throws {
        isSignedIn = true
    }

    func signOut() async {
        isSignedIn = false
    }

    func article(for request: ArticleRequest) async throws -> ArticleAnswer {
        let catalog = try WordCatalog.builtIn()
        let words = request.wordIDs.compactMap { catalog[$0] }
        let article = Article(
            id: UUID(),
            title: "A story with \(words.first?.examples.first?.parts.word ?? "")",
            paragraphs: words.compactMap { $0.examples.first?.text } + ["Nobody expected a zyzzyva."],
            words: words.compactMap { word in
                word.examples.first.map { Article.LearningWord(id: word.id, forms: [$0.parts.word]) }
            }
        )
        let nextAt = ArticleAnswer.NextAt(free: now().addingTimeInterval(6.5 * 86_400), premium: now().addingTimeInterval(16 * 3_600))
        return ArticleAnswer(article: article, nextAt: nextAt)
    }

    func report(_ report: ArticleReport) async throws {}

    func deleteAccount() async throws {
        isSignedIn = false
    }
}
#endif
