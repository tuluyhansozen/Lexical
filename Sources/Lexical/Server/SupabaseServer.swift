import Auth
import Foundation

/// The app's server, which runs at Supabase. Its code is in the `supabase` folder.
struct SupabaseServer: ArticleServer {
    private static let address = URL(string: "https://eubwsjhelmezexaurgeh.supabase.co")!
    /// Tells the server which app is calling. It is public and opens nothing by itself.
    private static let publishableKey = "sb_publishable_mrMU0rYl3Y7qlLT_pbUJpw_oMwK8aCK"
    /// Longer than the server takes to write an article.
    private static let timeout: TimeInterval = 150

    /// Keeps the learner signed in, with the key to the account in the Keychain.
    private let auth = AuthClient(
        url: address.appending(path: "auth/v1"),
        headers: ["apikey": publishableKey],
        localStorage: KeychainLocalStorage()
    )

    var isSignedIn: Bool { auth.currentSession != nil }

    func signIn(appleToken: String, nonce: String) async throws {
        _ = try await auth.signInWithIdToken(
            credentials: OpenIDConnectCredentials(provider: .apple, idToken: appleToken, nonce: nonce)
        )
    }

    /// Signs out on this iPhone even if the server can't be reached.
    func signOut() async {
        try? await auth.signOut(scope: .local)
    }

    func article(for request: ArticleRequest) async throws -> ArticleAnswer {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        do {
            return try await decoder.decode(ArticleAnswer.self, from: send(request, to: "article"))
        } catch let error as URLError where [.networkConnectionLost, .timedOut].contains(error.code) {
            // The server goes on writing when the connection ends.
            throw ArticleProblem.stillWriting
        }
    }

    func report(_ report: ArticleReport) async throws {
        try await send(report, to: "report")
    }

    func deleteAccount() async throws {
        try await send(nil, to: "account", method: "DELETE")
        await signOut()
    }

    @discardableResult
    private func send(_ body: (any Encodable)?, to function: String, method: String = "POST") async throws -> Data {
        var request = URLRequest(url: Self.address.appending(path: "functions/v1/\(function)"), timeoutInterval: Self.timeout)
        request.httpMethod = method
        request.httpBody = try body.map { try JSONEncoder().encode($0) }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(Self.publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(try await accessToken())", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200, 204: return data
        case 401: throw ArticleProblem.signedOut
        case 409: throw ArticleProblem.stillWriting
        case 429: throw ArticleProblem.refused
        default: throw ArticleProblem.failed
        }
    }

    private func accessToken() async throws -> String {
        do {
            return try await auth.session.accessToken
        } catch let error as URLError {
            throw error
        } catch {
            throw isSignedIn ? ArticleProblem.failed : ArticleProblem.signedOut
        }
    }
}
