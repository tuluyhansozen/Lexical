import Foundation
import LexicalCore
import Testing
@testable import Lexical

/// Getting articles from the server, with a stand-in that answers as told.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct ArticleServiceTests {
    private final class Server: ArticleServer {
        var isSignedIn = true
        var answer: Result<ArticleAnswer, any Error>
        private(set) var requests: [ArticleRequest] = []

        init(_ answer: Result<ArticleAnswer, any Error>) {
            self.answer = answer
        }

        func signIn(appleToken: String, nonce: String) async throws { isSignedIn = true }
        func signOut() async { isSignedIn = false }
        func report(_ report: ArticleReport) async throws {}
        func deleteAccount() async throws { isSignedIn = false }

        func article(for request: ArticleRequest) async throws -> ArticleAnswer {
            requests.append(request)
            return try answer.get()
        }
    }

    private static let answer = ArticleAnswer(
        article: Article(id: UUID(), title: "Title", paragraphs: ["Text."], words: []),
        nextAt: ArticleAnswer.NextAt(free: .distantFuture, premium: .distantFuture)
    )

    @Test func savesTheArticle() async throws {
        let server = Server(.success(Self.answer))
        let store = try makeStore()
        let service = ArticleService(server: server)
        service.writeArticle(for: store, purchase: "proof")
        #expect(service.isWriting)
        try await finish(service)
        #expect(store.articles == [Self.answer.article])
        #expect(service.problem == nil)
        #expect(server.requests.map(\.wordIDs.count) == [5])
        #expect(server.requests.map { Set($0.interests) } == [[.food, .space, .music]])
        #expect(server.requests.first?.purchase == "proof")
    }

    @Test func saysWhenTheServerStillHasTheLastArticle() async throws {
        let store = try makeStore()
        let service = ArticleService(server: Server(.success(Self.answer)))
        for _ in 1...2 {
            service.writeArticle(for: store, purchase: nil)
            try await finish(service)
        }
        #expect(store.articles.count == 1)
        #expect(service.problem == .tooEarly)
    }

    @Test func keepsTheAccountWithoutAConnection() async throws {
        let service = ArticleService(server: Server(.failure(URLError(.notConnectedToInternet))))
        service.writeArticle(for: try makeStore(), purchase: nil)
        try await finish(service)
        #expect(service.problem == .offline)
        #expect(service.isSignedIn)
    }

    @Test func signsOutWhenTheAccountIsGone() async throws {
        let service = ArticleService(server: Server(.failure(ArticleProblem.signedOut)))
        service.writeArticle(for: try makeStore(), purchase: nil)
        try await finish(service)
        #expect(service.problem == .signedOut)
        #expect(!service.isSignedIn)
    }

    @Test func readsTheServersAnswer() throws {
        let data = Data("""
        {"id": "4a1f6f0e-6f0f-4d0e-9d55-0b2f5a3c7c11", "level": "B1", "title": "Bread", "paragraphs": ["One."],
        "words": [{"id": 12, "forms": ["bread"]}], "nextAt": {"free": 1800000000000, "premium": 1700000000000}}
        """.utf8)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        let answer = try decoder.decode(ArticleAnswer.self, from: data)
        #expect(answer.article.title == "Bread")
        #expect(answer.nextAt.free == Date(timeIntervalSince1970: 1_800_000_000))
    }

    /// A learner who has just added five words.
    private func makeStore() throws -> LearningStore {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
        let store = try LearningStore(catalog: .builtIn(), container: Storage.open(at: folder.appending(path: "Learning.store")))
        try store.setLevel(rank: 1)
        try store.setInterests([.food, .space, .music])
        while let word = store.newWords.first { try store.add(word) }
        return store
    }

    private func finish(_ service: ArticleService) async throws {
        while service.isWriting { try await Task.sleep(for: .milliseconds(20)) }
    }
}
