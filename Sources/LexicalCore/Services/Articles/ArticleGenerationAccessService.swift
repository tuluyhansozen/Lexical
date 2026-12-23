import CryptoKit
import Foundation

/// Distinct user-safe generation outcomes; each maps to explicit UI copy
/// with a retry path where recovery is possible.
public enum ArticleGenerationError: Error, Equatable, LocalizedError {
    case qualityGateFailed(issues: String)
    case signInRequired
    case misconfigured(String)
    case attestationFailed
    case rateLimited(retryAfterSeconds: Int?)
    case quotaExhausted
    case serviceUnavailable
    case offline
    case requestInFlight

    public var errorDescription: String? {
        switch self {
        case .qualityGateFailed(let issues):
            return String(localized: "Article generation failed quality checks: \(issues)", bundle: .lexicalCore)
        case .signInRequired:
            return String(localized: "Sign in with Apple to generate new articles.", bundle: .lexicalCore)
        case .misconfigured(let reason):
            return String(localized: "The article service is not configured: \(reason)", bundle: .lexicalCore)
        case .attestationFailed:
            return String(localized: "This device could not be verified. Try again later.", bundle: .lexicalCore)
        case .rateLimited:
            return String(localized: "Too many requests right now. Try again in a moment.", bundle: .lexicalCore)
        case .quotaExhausted:
            return String(localized: "You've used this period's article generations.", bundle: .lexicalCore)
        case .serviceUnavailable:
            return String(localized: "The article service is temporarily unavailable.", bundle: .lexicalCore)
        case .offline:
            return String(localized: "You appear to be offline. Check your connection.", bundle: .lexicalCore)
        case .requestInFlight:
            return String(localized: "An article is already being generated.", bundle: .lexicalCore)
        }
    }
}

/// The production article path. The backend is the only quota authority:
/// it atomically reserves a slot, generates, and returns the article plus
/// a quota snapshot the client stores purely for display. Server-generated
/// articles require Sign in with Apple; local learning never does.
public actor ArticleGenerationAccessService {
    private let api: any ArticleBackendAPI
    private let sessionStore: any BackendSessionStoring
    private let appAttest: any AppAttestClientProtocol
    private let quotaCache: QuotaDisplayCache
    private let pendingRequestStore: any PendingArticleRequestStoring

    private var isGenerating = false

    public init(
        api: any ArticleBackendAPI,
        sessionStore: any BackendSessionStoring = KeychainBackendSessionStore(),
        appAttest: any AppAttestClientProtocol = DeviceCheckAppAttestClient(),
        quotaCache: QuotaDisplayCache = .shared,
        pendingRequestStore: any PendingArticleRequestStoring = KeychainPendingArticleRequestStore()
    ) {
        self.api = api
        self.sessionStore = sessionStore
        self.appAttest = appAttest
        self.quotaCache = quotaCache
        self.pendingRequestStore = pendingRequestStore
    }

    /// Reject overlapping requests; never give a caller another request's result.
    public func generateArticle(
        accountID: String,
        payload: ArticleGenerationRequestPayload,
        idempotencyKey: String = UUID().uuidString
    ) async throws -> ArticleGenerationResult {
        guard !isGenerating else { throw ArticleGenerationError.requestInFlight }
        isGenerating = true
        defer { isGenerating = false }
        return try await performGeneration(accountID: accountID, payload: payload, idempotencyKey: idempotencyKey)
    }

    private func performGeneration(
        accountID: String,
        payload: ArticleGenerationRequestPayload,
        idempotencyKey: String
    ) async throws -> ArticleGenerationResult {
        guard var session = sessionStore.load(), session.appleUserID == accountID else {
            throw ArticleGenerationError.signInRequired
        }

        if session.isAccessTokenExpired() {
            session = try await refreshSession(session)
        }

        let bodyData = try ArticleRequestEncoding.generation(payload)
        let assertion = try await makeAssertion(
            keyID: session.appAttestKeyID, requestBody: bodyData
        )
        try requireCurrent(session)

        do {
            let result = try await api.generateArticle(
                payload: payload,
                accessToken: session.accessToken,
                idempotencyKey: idempotencyKey,
                assertion: assertion
            )
            try requireCurrent(session)
            quotaCache.store(result.quota)
            return result
        } catch let error as ArticleBackendError {
            switch error {
            case .unauthorized:
                // One silent refresh, then an idempotent retry with the
                // same key: the backend returns the reserved result rather
                // than reserving twice.
                let refreshed = try await refreshSession(session)
                let retryAssertion = try await makeAssertion(
                    keyID: refreshed.appAttestKeyID, requestBody: bodyData
                )
                try requireCurrent(refreshed)
                do {
                    let result = try await api.generateArticle(
                        payload: payload,
                        accessToken: refreshed.accessToken,
                        idempotencyKey: idempotencyKey,
                        assertion: retryAssertion
                    )
                    try requireCurrent(refreshed)
                    quotaCache.store(result.quota)
                    return result
                } catch let retryError as ArticleBackendError {
                    if retryError == .unauthorized || retryError == .refreshRejected {
                        _ = try sessionStore.replace(ifCurrent: refreshed, with: nil)
                    }
                    throw Self.mapBackendError(retryError)
                }
            default:
                throw Self.mapBackendError(error)
            }
        }
    }

    private func refreshSession(_ session: BackendSession) async throws -> BackendSession {
        let refreshBody = try ArticleRequestEncoding.refresh(session.refreshToken)
        let assertion = try await makeAssertion(
            keyID: session.appAttestKeyID, requestBody: refreshBody
        )
        try requireCurrent(session)
        do {
            let tokens = try await api.refreshSession(
                refreshToken: session.refreshToken,
                assertion: assertion
            )
            var updated = session
            updated.accessToken = tokens.accessToken
            updated.accessTokenExpiresAt = tokens.accessTokenExpiresAt
            updated.refreshToken = tokens.refreshToken
            guard try sessionStore.replace(ifCurrent: session, with: updated) else {
                throw ArticleGenerationError.signInRequired
            }
            return updated
        } catch let error as ArticleBackendError {
            switch error {
            case .refreshRejected, .unauthorized:
                // Revoked or replayed: the whole session is dead. Clear it
                // and require a new explicit Apple authorization.
                _ = try sessionStore.replace(ifCurrent: session, with: nil)
                throw ArticleGenerationError.signInRequired
            default:
                throw Self.mapBackendError(error)
            }
        }
    }

    private func requireCurrent(_ session: BackendSession) throws {
        guard sessionStore.load() == session else { throw ArticleGenerationError.signInRequired }
    }

    /// Uses the same refresh and assertion path as generation. The server must
    /// confirm deletion/revocation before credentials are conditionally cleared.
    public func deleteAccount() async throws {
        guard !isGenerating else { throw ArticleGenerationError.requestInFlight }
        isGenerating = true
        defer { isGenerating = false }
        guard var session = sessionStore.load() else { throw ArticleGenerationError.signInRequired }
        if session.isAccessTokenExpired() { session = try await refreshSession(session) }
        for attempt in 0...1 {
            let proof = try await makeAssertion(keyID: session.appAttestKeyID, requestBody: Data())
            try requireCurrent(session)
            do {
                try await api.deleteAccount(accessToken: session.accessToken, assertion: proof)
                try pendingRequestStore.remove(for: session.appleUserID)
                if try sessionStore.replace(ifCurrent: session, with: nil) { quotaCache.clear() }
                return
            } catch let error as ArticleBackendError {
                if error == .unauthorized && attempt == 0 {
                    session = try await refreshSession(session)
                } else {
                    if error == .unauthorized || error == .refreshRejected {
                        _ = try sessionStore.replace(ifCurrent: session, with: nil)
                    }
                    throw Self.mapBackendError(error)
                }
            }
        }
    }

    private func makeAssertion(
        keyID: String,
        requestBody: Data
    ) async throws -> AppAttestProof {
        do {
            let challenge = try await api.attestationChallenge()
            let hash = AppAttestDigest.clientDataHash(
                challenge: challenge, requestBody: requestBody
            )
            let assertion = try await appAttest.generateAssertion(
                keyID: keyID, clientDataHash: hash
            )
            guard !assertion.isEmpty else { throw AppAttestError.assertionFailed }
            return AppAttestProof(keyID: keyID, challenge: challenge, assertion: assertion)
        } catch let error as ArticleBackendError {
            throw Self.mapBackendError(error)
        } catch {
            throw ArticleGenerationError.attestationFailed
        }
    }

    static func mapBackendError(_ error: ArticleBackendError) -> ArticleGenerationError {
        switch error {
        case .unauthorized, .refreshRejected:
            return .signInRequired
        case .attestationRejected:
            return .attestationFailed
        case .conflict:
            return .requestInFlight
        case .rateLimited(let retryAfter):
            return .rateLimited(retryAfterSeconds: retryAfter)
        case .quotaExhausted:
            return .quotaExhausted
        case .serverError:
            return .serviceUnavailable
        case .offline:
            return .offline
        case .invalidResponse:
            return .serviceUnavailable
        }
    }
}

/// Display-only quota cache. Syncing or editing it never grants generation
/// authority — the backend re-checks atomically on every request.
public final class QuotaDisplayCache: @unchecked Sendable {
    public static let shared = QuotaDisplayCache()
    public static let didChange = Notification.Name("LexicalArticleQuotaDidChange")

    private let lock = NSLock()
    private var snapshot: BackendQuotaSnapshot?

    public init() {}

    public func clear() {
        lock.withLock { snapshot = nil }
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }

    public func store(_ snapshot: BackendQuotaSnapshot) {
        lock.withLock { self.snapshot = snapshot }
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }

    public var current: BackendQuotaSnapshot? {
        lock.lock()
        defer { lock.unlock() }
        return snapshot
    }
}
