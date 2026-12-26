import Foundation
import LexicalCore

/// Everything the app asks its server.
protocol ArticleServer {
    var isSignedIn: Bool { get }
    func signIn(appleToken: String, nonce: String) async throws
    func signOut() async
    /// Asking again is safe: it never uses up a second article.
    func article(for request: ArticleRequest) async throws -> ArticleAnswer
    func report(_ report: ArticleReport) async throws
    /// Deletes the account and everything that the server keeps about it.
    func deleteAccount() async throws
}

/// The learner's words are sent as their numbers in the word list.
struct ArticleRequest: Encodable {
    let level: String
    let wordIDs: [Int]
    let interests: [Interest]
    /// Apple's proof of a Premium subscription.
    let purchase: String?
}

struct ArticleAnswer: Decodable {
    /// When the next article can be written.
    struct NextAt: Decodable {
        let free: Date
        let premium: Date
    }

    let article: Article
    let nextAt: NextAt

    private enum CodingKeys: CodingKey {
        case nextAt
    }

    init(article: Article, nextAt: NextAt) {
        self.article = article
        self.nextAt = nextAt
    }

    init(from decoder: any Decoder) throws {
        article = try Article(from: decoder)
        nextAt = try decoder.container(keyedBy: CodingKeys.self).decode(NextAt.self, forKey: .nextAt)
    }
}

struct ArticleReport: Encodable {
    let articleID: UUID
    let reason: String
}
