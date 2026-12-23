import Foundation
import XCTest
@testable import LexicalCore

final class ArticleGenerationAccessServiceTests: XCTestCase {
    private let payload = ArticleGenerationRequestPayload(topics: ["Science"], targetWords: ["insight"], lexicalRank: 2500)

    func testRequestCannotUseReplacementAccountsSession() async {
        let api = TestArticleBackend()
        let store = InMemoryBackendSessionStore(session: testSession())
        let service = ArticleGenerationAccessService(api: api, sessionStore: store, appAttest: HashAttester())
        do {
            _ = try await service.generateArticle(accountID: "different-account", payload: payload)
            XCTFail("Account mismatch")
        } catch { XCTAssertEqual(error as? ArticleGenerationError, .signInRequired) }
        let keys = await api.generationKeys
        XCTAssertTrue(keys.isEmpty)
    }

    func testSignOutDuringRefreshCannotRestoreSession() async {
        let store = InMemoryBackendSessionStore(session: testSession(expired: true))
        let api = TestArticleBackend(onRefresh: { store.clear() })
        let service = ArticleGenerationAccessService(api: api, sessionStore: store, appAttest: HashAttester())
        do {
            _ = try await service.generateArticle(accountID: "apple-test", payload: payload)
            XCTFail("Signed out during refresh")
        } catch { XCTAssertEqual(error as? ArticleGenerationError, .signInRequired) }
        XCTAssertNil(store.load())
    }

    func testSignedOutDoesNotCallBackend() async {
        let api = TestArticleBackend()
        let service = ArticleGenerationAccessService(api: api, sessionStore: InMemoryBackendSessionStore(), appAttest: HashAttester())
        do {
            _ = try await service.generateArticle(accountID: "apple-test", payload: payload)
            XCTFail("Signed out")
        } catch { XCTAssertEqual(error as? ArticleGenerationError, .signInRequired) }
        let calls = await api.generationKeys
        XCTAssertTrue(calls.isEmpty)
    }

    func testExpiredSessionRefreshesAndCachesServerQuota() async throws {
        let api = TestArticleBackend()
        let store = InMemoryBackendSessionStore(session: testSession(expired: true))
        let quota = QuotaDisplayCache()
        let service = ArticleGenerationAccessService(api: api, sessionStore: store, appAttest: HashAttester(), quotaCache: quota)
        _ = try await service.generateArticle(accountID: "apple-test", payload: payload, idempotencyKey: "stable")
        XCTAssertEqual(store.load()?.refreshToken, "rotated-refresh")
        XCTAssertEqual(store.load()?.accessToken, "new-access")
        XCTAssertEqual(quota.current?.remainingInWindow, 0)
        let proof = await api.refreshAssertion
        XCTAssertEqual(
            proof,
            AppAttestDigest.clientDataHash(challenge: Data([9]), requestBody: try ArticleRequestEncoding.refresh("old-refresh"))
        )
    }

    func testUnauthorizedRetriesWithSameIdempotencyKeyThenClearsRejectedSession() async {
        let api = TestArticleBackend(generationErrors: [.unauthorized, .unauthorized])
        let store = InMemoryBackendSessionStore(session: testSession())
        let service = ArticleGenerationAccessService(api: api, sessionStore: store, appAttest: HashAttester())
        do {
            _ = try await service.generateArticle(accountID: "apple-test", payload: payload, idempotencyKey: "stable")
            XCTFail("Unauthorized")
        } catch { XCTAssertEqual(error as? ArticleGenerationError, .signInRequired) }
        XCTAssertNil(store.load(), "A rejected refreshed session must not survive")
        let keys = await api.generationKeys
        XCTAssertEqual(keys, ["stable", "stable"])
    }

    func testRejectedRefreshClearsCredentialsButOfflineRefreshKeepsThem() async {
        for error in [ArticleBackendError.refreshRejected, .offline] {
            let api = TestArticleBackend(refreshError: error)
            let store = InMemoryBackendSessionStore(session: testSession(expired: true))
            let service = ArticleGenerationAccessService(api: api, sessionStore: store, appAttest: HashAttester())
            do {
                _ = try await service.generateArticle(accountID: "apple-test", payload: payload)
                XCTFail("Refresh should fail")
            } catch { }
            XCTAssertEqual(store.load() == nil, error == .refreshRejected)
        }
    }

    func testConcurrentDifferentRequestsAreNotSilentlyJoined() async {
        let api = TestArticleBackend(blockGeneration: true)
        let service = ArticleGenerationAccessService(
            api: api,
            sessionStore: InMemoryBackendSessionStore(session: testSession()),
            appAttest: HashAttester()
        )
        let first = Task { try await service.generateArticle(accountID: "apple-test", payload: payload, idempotencyKey: "one") }
        await api.waitUntilGenerationStarted()
        let other = ArticleGenerationRequestPayload(topics: ["Art"], targetWords: ["canvas"], lexicalRank: 1000)
        do {
            _ = try await service.generateArticle(accountID: "apple-test", payload: other, idempotencyKey: "two")
            XCTFail("Different requests must not receive the first caller's article")
        } catch { XCTAssertEqual(error as? ArticleGenerationError, .requestInFlight) }
        await api.releaseGeneration()
        _ = try? await first.value
    }
}

func testSession(expired: Bool = false) -> BackendSession {
    BackendSession(
        appleUserID: "apple-test",
        accessToken: "old-access",
        accessTokenExpiresAt: expired ? .distantPast : .distantFuture,
        refreshToken: "old-refresh",
        appAttestKeyID: "test-key"
    )
}

struct HashAttester: AppAttestClientProtocol {
    func generateKey() async throws -> String { "test-key" }
    func attestKey(keyID: String, clientDataHash: Data) async throws -> Data { clientDataHash }
    func generateAssertion(keyID: String, clientDataHash: Data) async throws -> Data { clientDataHash }
}

actor TestArticleBackend: ArticleBackendAPI {
    var generationKeys: [String] = []
    var refreshAssertion: Data?
    var deletedAccessToken: String?
    var generationErrors: [ArticleBackendError]
    let refreshError: ArticleBackendError?
    let blockGeneration: Bool
    let onRefresh: (@Sendable () -> Void)?
    let deleteError: ArticleBackendError?
    private var startedWaiters: [CheckedContinuation<Void, Never>] = []
    private var release: CheckedContinuation<Void, Never>?

    init(
        generationErrors: [ArticleBackendError] = [],
        refreshError: ArticleBackendError? = nil,
        blockGeneration: Bool = false,
        onRefresh: (@Sendable () -> Void)? = nil,
        deleteError: ArticleBackendError? = nil
    ) {
        self.generationErrors = generationErrors
        self.refreshError = refreshError
        self.blockGeneration = blockGeneration
        self.onRefresh = onRefresh
        self.deleteError = deleteError
    }
    func attestationChallenge() async throws -> Data { Data([9]) }
    func exchangeAppleCredential(
        identityToken: Data,
        authorizationCode: Data,
        appAttestKeyID: String,
        nonce: String,
        attestation: AppAttestProof
    ) async throws -> BackendSessionTokens { tokens }
    func refreshSession(refreshToken: String, assertion: AppAttestProof) async throws -> BackendSessionTokens {
        refreshAssertion = assertion.assertion
        if let refreshError { throw refreshError }
        onRefresh?()
        return tokens
    }
    func generateArticle(
        payload: ArticleGenerationRequestPayload,
        accessToken: String,
        idempotencyKey: String,
        assertion: AppAttestProof
    ) async throws -> ArticleGenerationResult {
        generationKeys.append(idempotencyKey)
        if blockGeneration {
            await withCheckedContinuation { continuation in
                release = continuation
                startedWaiters.forEach { $0.resume() }
                startedWaiters.removeAll()
            }
        }
        if !generationErrors.isEmpty { throw generationErrors.removeFirst() }
        return ArticleGenerationResult(
            articleId: UUID(),
            title: "Test",
            bodyText: "Body",
            targetWords: payload.targetWords,
            quota: BackendQuotaSnapshot(remainingInWindow: 0, windowEndsAt: .distantFuture)
        )
    }
    func deleteAccount(accessToken: String, assertion: AppAttestProof) async throws {
        deletedAccessToken = accessToken
        if let deleteError { throw deleteError }
    }
    func waitUntilGenerationStarted() async {
        if !generationKeys.isEmpty { return }
        await withCheckedContinuation { startedWaiters.append($0) }
    }
    func releaseGeneration() { release?.resume(); release = nil }
    private var tokens: BackendSessionTokens {
        BackendSessionTokens(accessToken: "new-access", accessTokenExpiresAt: .distantFuture, refreshToken: "rotated-refresh")
    }
}
