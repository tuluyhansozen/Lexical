import LexicalCore
import Observation

/// The learner's account, and the article that is being written. Writing goes
/// on when the learner leaves the screen.
@Observable
final class ArticleService {
    /// Together these wait longer than the server takes at most.
    private static let mostTries = 30
    private static let pauseBetweenTries = Duration.seconds(6)

    private(set) var isSignedIn: Bool
    private(set) var isWriting = false
    /// Why the last article didn't arrive.
    private(set) var problem: ArticleProblem?

    @ObservationIgnored private let server: any ArticleServer

    init(server: any ArticleServer) {
        self.server = server
        isSignedIn = server.isSignedIn
    }

    func signIn(appleToken: String, nonce: String) async throws {
        try await server.signIn(appleToken: appleToken, nonce: nonce)
        isSignedIn = true
        problem = nil
    }

    func signOut() async {
        await server.signOut()
        isSignedIn = false
    }

    func deleteAccount() async throws {
        try await server.deleteAccount()
        isSignedIn = false
    }

    func report(_ article: Article, reason: String) async throws {
        try await server.report(ArticleReport(articleID: article.id, reason: reason))
    }

    /// Asks for the next article and saves it.
    func writeArticle(for store: LearningStore, purchase: String?) {
        guard !isWriting else { return }
        isWriting = true
        problem = nil
        let request = ArticleRequest(
            level: store.articleLevel,
            wordIDs: store.wordsForNextArticle.map(\.id),
            interests: Array(store.interests),
            purchase: purchase
        )
        Task {
            do {
                try save(try await article(for: request), in: store)
            } catch {
                problem = ArticleProblem(error)
                if problem == .signedOut { await signOut() }
            }
            isWriting = false
        }
    }

    private func article(for request: ArticleRequest) async throws -> ArticleAnswer {
        for _ in 1..<Self.mostTries {
            do {
                return try await server.article(for: request)
            } catch ArticleProblem.stillWriting {
                try await Task.sleep(for: Self.pauseBetweenTries)
            }
        }
        return try await server.article(for: request)
    }

    private func save(_ answer: ArticleAnswer, in store: LearningStore) throws {
        // The learner can delete everything while the article is being written.
        guard store.hasLearner else { return }
        let isNew = !store.articles.contains { $0.id == answer.article.id }
        try store.save(answer.article, nextWithoutPremium: answer.nextAt.free, nextWithPremium: answer.nextAt.premium)
        if !isNew { problem = .tooEarly }
    }
}
