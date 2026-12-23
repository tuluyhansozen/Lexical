import Foundation
#if canImport(AuthenticationServices)
    import AuthenticationServices
#endif

public enum AccountAuthState: Equatable, Sendable {
    case signedOut
    case signedIn(appleUserID: String)
    case revoked
}

public enum AccountDeletionError: Error, Equatable, LocalizedError {
    case signInRequired
    case serverUnconfirmed(String)

    public var errorDescription: String? {
        switch self {
        case .signInRequired: return String(localized: "Sign in again to delete your article-service account.", bundle: .lexicalCore)
        case .serverUnconfirmed:
            return String(
                localized: "Account deletion could not be confirmed. Your local learning data is unchanged. Please retry.",
                bundle: .lexicalCore
            )
        }
    }
}

/// Seam over `ASAuthorizationAppleIDProvider.getCredentialState` so tests
/// can simulate revocation.
public protocol AppleCredentialStateProviding: Sendable {
    func credentialState(forUserID userID: String) async -> AccountCredentialState
}

public enum AccountCredentialState: Sendable, Equatable {
    case authorized
    case revoked
    case notFound
    case unknown
}

public struct SystemAppleCredentialStateProvider: AppleCredentialStateProviding {
    public init() {}

    public func credentialState(forUserID userID: String) async -> AccountCredentialState {
        #if canImport(AuthenticationServices) && !os(watchOS)
            await withCheckedContinuation { continuation in
                ASAuthorizationAppleIDProvider().getCredentialState(
                    forUserID: userID
                ) { state, _ in
                    switch state {
                    case .authorized:
                        continuation.resume(returning: .authorized)
                    case .revoked:
                        continuation.resume(returning: .revoked)
                    case .notFound:
                        continuation.resume(returning: .notFound)
                    default:
                        continuation.resume(returning: .unknown)
                    }
                }
            }
        #else
            return .unknown
        #endif
    }
}

/// Account identity for the article service. Learning stays available while
/// signed out; only server-generated articles require Sign in with Apple.
/// The client never synthesizes an iCloud email or trusts a client-supplied
/// identity — the backend verifies the Apple identity token itself.
@MainActor
public final class AccountSession: ObservableObject {
    @Published public private(set) var state: AccountAuthState = .signedOut
    @Published public private(set) var signInNonce: String?
    private var signInChallenge: Data?
    private var signInRevision: UInt64 = 0

    private let sessionStore: any BackendSessionStoring
    private let credentialProvider: any AppleCredentialStateProviding
    private let api: (any ArticleBackendAPI)?
    private let appAttest: any AppAttestClientProtocol
    private let accessService: ArticleGenerationAccessService?

    public init(
        sessionStore: any BackendSessionStoring = KeychainBackendSessionStore(),
        credentialProvider: any AppleCredentialStateProviding = SystemAppleCredentialStateProvider(),
        api: (any ArticleBackendAPI)? = nil,
        appAttest: any AppAttestClientProtocol = DeviceCheckAppAttestClient(),
        accessService: ArticleGenerationAccessService? = nil
    ) {
        self.sessionStore = sessionStore
        self.credentialProvider = credentialProvider
        self.api = api
        self.appAttest = appAttest
        self.accessService = accessService ?? api.map {
            ArticleGenerationAccessService(api: $0, sessionStore: sessionStore, appAttest: appAttest)
        }
        if let session = sessionStore.load() {
            state = .signedIn(appleUserID: session.appleUserID)
        }
    }

    /// Launch/foreground check: a revoked or missing Apple credential
    /// invalidates server generation but leaves local learning untouched.
    public func refreshCredentialState() async {
        guard let session = sessionStore.load() else {
            state = .signedOut
            return
        }
        let credentialState = await credentialProvider.credentialState(
            forUserID: session.appleUserID
        )
        guard sessionStore.load() == session else {
            synchronizeState()
            return
        }
        switch credentialState {
        case .authorized, .unknown:
            state = .signedIn(appleUserID: session.appleUserID)
        case .revoked, .notFound:
            do {
                if try sessionStore.replace(ifCurrent: session, with: nil) {
                    QuotaDisplayCache.shared.clear()
                    state = .revoked
                } else { synchronizeState() }
            } catch { state = .revoked }
        }
    }

    /// Completes Sign in with Apple: registers an App Attest key when
    /// needed, exchanges the one-time Apple credential for a rotating
    /// backend session, and stores only the backend session in Keychain.
    public func completeSignIn(
        appleUserID: String,
        identityToken: Data,
        authorizationCode: Data
    ) async throws {
        guard let api else {
            throw ArticleGenerationError.misconfigured(
                "no article backend is configured"
            )
        }
        guard !identityToken.isEmpty, !authorizationCode.isEmpty, !appleUserID.isEmpty,
              let challenge = signInChallenge, let nonce = signInNonce else {
            throw ArticleGenerationError.signInRequired
        }
        cancelSignIn()
        let revision = signInRevision
        let previousSession = sessionStore.load()
        let keyID = try await appAttest.generateKey()
        let body = try ArticleRequestEncoding.appleCredential(
            identityToken: identityToken,
            authorizationCode: authorizationCode,
            keyID: keyID,
            nonce: nonce
        )
        let attestation = try await appAttest.attestKey(
            keyID: keyID,
            clientDataHash: AppAttestDigest.clientDataHash(challenge: challenge, requestBody: body)
        )
        guard !attestation.isEmpty else { throw ArticleGenerationError.attestationFailed }

        let tokens = try await api.exchangeAppleCredential(
            identityToken: identityToken,
            authorizationCode: authorizationCode,
            appAttestKeyID: keyID,
            nonce: nonce,
            attestation: AppAttestProof(keyID: keyID, challenge: challenge, assertion: attestation)
        )
        guard signInRevision == revision else { throw ArticleGenerationError.signInRequired }
        let newSession = BackendSession(
            appleUserID: appleUserID,
            accessToken: tokens.accessToken,
            accessTokenExpiresAt: tokens.accessTokenExpiresAt,
            refreshToken: tokens.refreshToken,
            appAttestKeyID: keyID
        )
        guard try sessionStore.replace(ifCurrent: previousSession, with: newSession) else {
            throw ArticleGenerationError.signInRequired
        }
        QuotaDisplayCache.shared.clear()
        state = .signedIn(appleUserID: appleUserID)
    }

    /// Fetch before presenting Apple's sheet, so the returned identity token
    /// contains a nonce the backend already knows and can consume once.
    public func prepareSignIn() async throws {
        guard let api else { throw ArticleGenerationError.misconfigured("no article backend is configured") }
        cancelSignIn()
        let revision = signInRevision
        let challenge = try await api.attestationChallenge()
        guard revision == signInRevision else { throw CancellationError() }
        guard !challenge.isEmpty else { throw ArticleGenerationError.attestationFailed }
        signInChallenge = challenge
        signInNonce = challenge.base64EncodedString()
    }

    public func cancelSignIn() {
        signInRevision &+= 1
        signInChallenge = nil
        signInNonce = nil
    }

    public func signOut() throws {
        cancelSignIn()
        guard try sessionStore.replace(ifCurrent: sessionStore.load(), with: nil) else {
            throw ArticleGenerationError.serviceUnavailable
        }
        QuotaDisplayCache.shared.clear()
        state = .signedOut
    }

    /// Deletes the account server-side first; local credentials clear only
    /// after the server confirms. Whether local learning data is also
    /// erased is a separate, explicit user choice handled by the caller.
    public func deleteAccount() async throws {
        guard let accessService, sessionStore.load() != nil else {
            throw AccountDeletionError.signInRequired
        }
        do {
            try await accessService.deleteAccount()
        } catch ArticleGenerationError.signInRequired {
            synchronizeState()
            throw AccountDeletionError.signInRequired
        } catch {
            // Partial/network failure: credentials stay so the user can
            // retry; nothing is silently dropped.
            throw AccountDeletionError.serverUnconfirmed(
                "backend confirmation unavailable"
            )
        }
        cancelSignIn()
        synchronizeState()
    }

    private func synchronizeState() {
        state = sessionStore.load().map { .signedIn(appleUserID: $0.appleUserID) } ?? .signedOut
    }
}
