import AuthenticationServices
import CryptoKit
import SwiftUI

/// Apple's button, and the message if signing in fails.
struct AppleSignIn: View {
    @Environment(ArticleService.self) private var service
    @Environment(\.colorScheme) private var colorScheme
    let onSuccess: () -> Void
    /// Ties Apple's answer to this request, so that nobody can use it again.
    @State private var nonce = UUID().uuidString
    @State private var isSigningIn = false
    @State private var problem: ArticleProblem?

    var body: some View {
        if let problem {
            Text(problem == .offline ? problem.message : "Signing in didn't work. Try again.")
                .font(.footnote)
                .foregroundStyle(Color(.softInk))
        }
        SignInWithAppleButton(.continue) { request in
            request.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
        } onCompletion: { result in
            Task { await finish(result) }
        }
        .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
        // Apple's button keeps its shape when the style changes, so make a new one.
        .id(colorScheme)
        .frame(height: 50)
        .clipShape(.capsule)
        .disabled(isSigningIn)
    }

    private func finish(_ result: Result<ASAuthorization, any Error>) async {
        isSigningIn = true
        defer { isSigningIn = false }
        do {
            guard let credential = try result.get().credential as? ASAuthorizationAppleIDCredential,
                  let token = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) })
            else { throw ArticleProblem.failed }
            try await service.signIn(appleToken: token, nonce: nonce)
            onSuccess()
        } catch ASAuthorizationError.canceled {
            problem = nil
        } catch {
            problem = ArticleProblem(error)
        }
    }
}
