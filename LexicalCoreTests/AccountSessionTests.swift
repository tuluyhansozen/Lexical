import Foundation
import XCTest
@testable import LexicalCore

@MainActor
final class AccountSessionTests: XCTestCase {
    func testPersistedSessionContainsOnlyRefreshCredentialsAndRestoresExpiredAccess() throws {
        let session = testSession()
        let data = try JSONEncoder().encode(session)
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNil(json["accessToken"])
        XCTAssertNil(json["accessTokenExpiresAt"])
        let restored = try JSONDecoder().decode(BackendSession.self, from: data)
        XCTAssertEqual(restored.appleUserID, session.appleUserID)
        XCTAssertEqual(restored.refreshToken, session.refreshToken)
        XCTAssertEqual(restored.appAttestKeyID, session.appAttestKeyID)
        XCTAssertTrue(restored.isAccessTokenExpired())
        XCTAssertTrue(restored.accessToken.isEmpty)
    }

    func testDeletionRefreshesExpiredSessionBeforeDeleting() async throws {
        let api = TestArticleBackend()
        let store = InMemoryBackendSessionStore(session: testSession(expired: true))
        let pendingStore = TestPendingRequestStore()
        let journal = ArticleGenerationRequestJournal(store: pendingStore)
        _ = try journal.request(
            accountID: "apple-test",
            payload: ArticleGenerationRequestPayload(topics: [], targetWords: [], lexicalRank: 2500)
        )
        let access = ArticleGenerationAccessService(
            api: api, sessionStore: store, appAttest: HashAttester(), pendingRequestStore: pendingStore
        )
        let account = AccountSession(sessionStore: store, api: api, appAttest: HashAttester(), accessService: access)
        try await account.deleteAccount()
        let accessToken = await api.deletedAccessToken
        XCTAssertEqual(accessToken, "new-access")
        XCTAssertNil(store.load())
        XCTAssertNil(try pendingStore.load(for: "apple-test"))
        XCTAssertEqual(account.state, .signedOut)
    }

    func testFailedDeletionKeepsCredentialsForRetry() async {
        let store = InMemoryBackendSessionStore(session: testSession())
        let account = AccountSession(sessionStore: store, api: TestArticleBackend(deleteError: .offline), appAttest: HashAttester())
        do { try await account.deleteAccount(); XCTFail("Deletion must be confirmed") } catch { }
        XCTAssertNotNil(store.load())
    }

    func testRevocationCheckCannotClearReplacementAccount() async throws {
        let store = InMemoryBackendSessionStore(session: testSession())
        var replacement = testSession()
        replacement.appleUserID = "replacement"
        let provider = ReplacingCredentialProvider(store: store, replacement: replacement)
        let account = AccountSession(sessionStore: store, credentialProvider: provider)
        await account.refreshCredentialState()
        XCTAssertEqual(store.load(), replacement)
        XCTAssertEqual(account.state, .signedIn(appleUserID: "replacement"))
    }
    func testSignInBindsAppleNonceAndAttestationToServerChallenge() async throws {
        let api = TestArticleBackend()
        let store = InMemoryBackendSessionStore()
        let account = AccountSession(sessionStore: store, api: api, appAttest: HashAttester())
        try await account.prepareSignIn()
        XCTAssertEqual(account.signInNonce, Data([9]).base64EncodedString())
        try await account.completeSignIn(
            appleUserID: "apple-test",
            identityToken: Data("identity".utf8),
            authorizationCode: Data("code".utf8)
        )
        XCTAssertEqual(account.state, .signedIn(appleUserID: "apple-test"))
        XCTAssertNil(account.signInNonce, "Nonce is one use")
    }
    func testRevokedCredentialClearsOnlyArticleSession() async {
        let store = InMemoryBackendSessionStore(session: testSession())
        let account = AccountSession(sessionStore: store, credentialProvider: CredentialStateStub(state: .revoked))
        await account.refreshCredentialState()
        XCTAssertEqual(account.state, .revoked)
        XCTAssertNil(store.load())
    }

    func testSignInRejectsMissingAppleTokens() async {
        let store = InMemoryBackendSessionStore()
        let account = AccountSession(sessionStore: store, api: TestArticleBackend(), appAttest: HashAttester())
        do {
            try await account.completeSignIn(appleUserID: "apple-test", identityToken: Data(), authorizationCode: Data())
            XCTFail("Empty credentials cannot sign in")
        } catch { }
        XCTAssertNil(store.load())
    }
}

struct CredentialStateStub: AppleCredentialStateProviding {
    let state: AccountCredentialState
    func credentialState(forUserID userID: String) async -> AccountCredentialState { state }
}

private struct ReplacingCredentialProvider: AppleCredentialStateProviding {
    let store: InMemoryBackendSessionStore
    let replacement: BackendSession
    func credentialState(forUserID userID: String) async -> AccountCredentialState {
        try? store.save(replacement)
        return .revoked
    }
}
