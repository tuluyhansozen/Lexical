import AuthenticationServices
import LexicalCore
import SwiftData
import SwiftUI

struct ArticleAccountSection: View {
    @ObservedObject var accountSession: AccountSession
    let isConfigured: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @AppStorage(OnboardingStorageKeys.completed) private var hasCompletedOnboarding = false
    @State private var accountError: String?
    @State private var confirmDeletion = false
    @State private var offerLocalErase = false
    @State private var isDeleting = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !isConfigured {
                Text("Article generation is not configured for this build. Your vocabulary, practice, and saved articles remain available.")
                    .accessibilityIdentifier("reading.serviceUnavailable")
            } else if case .signedIn = accountSession.state {
                // Apple only supplies a name/email on the first authorization
                // and this app never stores them, so nothing is shown here.
                Text("Signed in with Apple for article generation")
                    .accessibilityIdentifier("account.signedIn")
                Button("Sign out") {
                    do {
                        try accountSession.signOut()
                    } catch { accountError = String(localized: "Sign-out could not be completed. Please retry.") }
                }
                .frame(minHeight: 44)
                Button("Delete article-service account", role: .destructive) { confirmDeletion = true }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("account.delete")
            } else {
                Text("Sign in to generate articles. You can keep learning without an account.")
                LexicalSignInWithAppleButton(accountSession: accountSession)
            }
            if isDeleting { ProgressView("Deleting account…") }
            if let accountError { Text(accountError).accessibilityIdentifier("account.error") }
        }
        .font(.callout)
        .disabled(isDeleting)
        .confirmationDialog("Delete your article-service account?", isPresented: $confirmDeletion, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) {
                Task {
                    isDeleting = true
                    defer { isDeleting = false }
                    do {
                        try await accountSession.deleteAccount()
                        accountError = nil
                        // Only after the server confirmed: ask about local data separately.
                        offerLocalErase = true
                    } catch { accountError = error.localizedDescription }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("""
                The server must confirm removal of your account, sessions, quota, and request data. \
                You will be asked separately whether to erase learning data on this device. \
                This does not cancel an App Store subscription.
                """)
        }
        .confirmationDialog("Also erase learning data on this device?", isPresented: $offerLocalErase, titleVisibility: .visible) {
            Button("Erase local learning data", role: .destructive) {
                do {
                    try LearningDataEraser.eraseAll(in: modelContext)
                    hasCompletedOnboarding = false
                } catch { accountError = String(localized: "Local data could not be erased: \(error.localizedDescription)") }
            }
            Button("Keep local learning data", role: .cancel) {}
        } message: {
            Text("""
                Your account is deleted. Vocabulary, review history, and saved articles on this device \
                are still here unless you erase them now.
                """)
        }
        .task { await accountSession.refreshCredentialState() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await accountSession.refreshCredentialState() } }
        }
    }
}

/// Sign in with Apple entry point for the article service. Local learning
/// never requires an account; this gate applies only to server-generated
/// articles.
struct LexicalSignInWithAppleButton: View {
    @ObservedObject var accountSession: AccountSession
    @Environment(\.colorScheme) private var colorScheme
    @State private var errorMessage: String?
    @State private var isSigningIn = false

    var body: some View {
        VStack(spacing: 8) {
            SignInWithAppleButton(.signIn) { request in
                request.requestedScopes = [.fullName]
                request.nonce = accountSession.signInNonce
                isSigningIn = true
            } onCompletion: { result in
                handle(result)
            }
            .signInWithAppleButtonStyle(
                colorScheme == .dark ? .white : .black
            )
            .frame(height: 48)
            .accessibilityIdentifier("account.signInWithApple")
            .disabled(accountSession.signInNonce == nil || isSigningIn)

            if let errorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                Button("Retry sign-in setup") { Task { await prepare() } }
                    .frame(minHeight: 44)
            }
        }
        .task { await prepare() }
    }

    private func prepare() async {
        do {
            try await accountSession.prepareSignIn()
            errorMessage = nil
        } catch { errorMessage = String(localized: "Sign-in is unavailable. Check your connection and try again.") }
    }

    private func handle(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let authorization):
            guard let credential = authorization.credential
                as? ASAuthorizationAppleIDCredential,
                let identityToken = credential.identityToken,
                let authorizationCode = credential.authorizationCode else {
                errorMessage = String(localized: "Apple did not return a usable credential.")
                isSigningIn = false
                accountSession.cancelSignIn()
                return
            }
            Task { @MainActor in
                defer { isSigningIn = false }
                do {
                    try await accountSession.completeSignIn(
                        appleUserID: credential.user,
                        identityToken: identityToken,
                        authorizationCode: authorizationCode
                    )
                    errorMessage = nil
                } catch {
                    errorMessage = String(localized: "Sign-in could not be completed. Please try again.")
                }
            }
        case .failure(let error):
            isSigningIn = false
            accountSession.cancelSignIn()
            if (error as? ASAuthorizationError)?.code == .canceled {
                Task { await prepare() }
                return
            }
            errorMessage = error.localizedDescription
        }
    }
}
