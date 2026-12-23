import Foundation
import XCTest
@testable import LexicalCore

final class ArticleServiceContractTests: XCTestCase {
    func testAcceptedDeletionIsNotCompletedDeletion() async throws {
        let api = try makeAPI(recorder: RequestRecorder(), status: 202)
        do {
            try await api.deleteAccount(
                accessToken: "test",
                assertion: AppAttestProof(keyID: "key", challenge: Data([9]), assertion: Data([1]))
            )
            XCTFail("202 Accepted must not clear the client's credentials")
        } catch { XCTAssertEqual(error as? ArticleBackendError, .invalidResponse) }
    }

    @MainActor
    func testQuotaRejectionRetiresRequestButAmbiguousFailureKeepsIt() throws {
        let store = TestPendingRequestStore()
        let journal = ArticleGenerationRequestJournal(store: store)
        let original = ArticleGenerationRequestPayload(topics: [], targetWords: [], lexicalRank: 2500)
        let pending = try journal.request(accountID: "account-a", payload: original)
        try journal.recordFailure(.serviceUnavailable, for: pending)
        XCTAssertEqual(try store.load(for: "account-a"), pending)
        try journal.recordFailure(.quotaExhausted, for: pending)
        var premium = original
        premium.transactionJWS = "new-premium-proof"
        let next = try journal.request(accountID: "account-a", payload: premium)
        XCTAssertEqual(next.payload.transactionJWS, "new-premium-proof")
        XCTAssertNotEqual(next.idempotencyKey, pending.idempotencyKey)
    }
    @MainActor
    func testRetryRestoresOriginalBodyAndKeyAcrossJournalInstances() throws {
        let store = TestPendingRequestStore()
        let payload = ArticleGenerationRequestPayload(
            topics: ["Science"],
            targetWords: ["insight"],
            lexicalRank: 2500,
            transactionJWS: "original-proof"
        )
        let first = try ArticleGenerationRequestJournal(store: store).request(accountID: "account-a", payload: payload)
        var changed = payload
        changed.targetWords = ["canvas"]
        changed.transactionJWS = "renewed-proof"
        let second = try ArticleGenerationRequestJournal(store: store).request(accountID: "account-a", payload: changed)
        XCTAssertEqual(second, first)
        let otherAccount = try ArticleGenerationRequestJournal(store: store).request(accountID: "account-b", payload: changed)
        XCTAssertNotEqual(otherAccount.idempotencyKey, first.idempotencyKey)
    }
    func testEndpointRejectsCredentialsAndNonEndpointComponents() throws {
        for raw in ["https://user:password@example.com", "https://example.com?token=secret", "https://example.com#fragment"] {
            XCTAssertThrowsError(try ArticleServiceConfiguration.validated(url: XCTUnwrap(URL(string: raw))), raw)
        }
    }

    func testGenerationTransportPreservesTheSignedBytes() async throws {
        let payload = ArticleGenerationRequestPayload(topics: ["Science"], targetWords: ["café", "https://example.com"], lexicalRank: 2500)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let expectedBody = try encoder.encode(payload)
        let recorder = RequestRecorder()
        let api = try makeAPI(recorder: recorder)
        let proof = AppAttestProof(keyID: "test-key", challenge: Data([9]), assertion: Data([1]))
        _ = try? await api.generateArticle(payload: payload, accessToken: "test-access", idempotencyKey: "test-id", assertion: proof)
        let request = try XCTUnwrap(recorder.request)
        XCTAssertEqual(try body(of: request), expectedBody)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Idempotency-Key"), "test-id")
        XCTAssertEqual(request.url?.path, "/v1/article-generations")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-App-Attest-Key-ID"), "test-key")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-App-Attest-Challenge"), Data([9]).base64EncodedString())
    }

    func testHTTPStatusMapping() async throws {
        let cases: [StatusExpectation] = [
            .init(status: 401, expected: .unauthorized), .init(status: 403, expected: .attestationRejected),
            .init(status: 409, expected: .conflict),
            .init(status: 429, headers: ["Retry-After": "30"], expected: .rateLimited(retryAfterSeconds: 30)),
            .init(status: 429, headers: ["X-Quota-Scope": "window"], expected: .quotaExhausted),
            .init(status: 503, expected: .serverError(statusCode: 503)), .init(status: 200, expected: .invalidResponse)
        ]
        for sample in cases {
            let api = try makeAPI(recorder: RequestRecorder(), status: sample.status, headers: sample.headers)
            do {
                _ = try await api.attestationChallenge()
                XCTFail("Expected rejection for \(sample.status)")
            } catch {
                XCTAssertEqual(error as? ArticleBackendError, sample.expected)
            }
        }
    }

    private struct StatusExpectation {
        let status: Int
        var headers: [String: String] = [:]
        let expected: ArticleBackendError
    }

    private func makeAPI(recorder: RequestRecorder, status: Int = 503, headers: [String: String] = [:]) throws -> HTTPArticleBackendAPI {
        ContractURLProtocol.handler = { request in
            recorder.record(request)
            return (HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!, Data())
        }
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [ContractURLProtocol.self]
        return HTTPArticleBackendAPI(
            configuration: try .validated(url: XCTUnwrap(URL(string: "https://example.com"))),
            session: URLSession(configuration: config)
        )
    }

    private func body(of request: URLRequest) throws -> Data {
        if let data = request.httpBody { return data }
        let stream = try XCTUnwrap(request.httpBodyStream)
        stream.open()
        defer { stream.close() }
        var data = Data()
        var bytes = [UInt8](repeating: 0, count: 1024)
        while stream.hasBytesAvailable {
            let count = stream.read(&bytes, maxLength: bytes.count)
            guard count > 0 else { break }
            data.append(contentsOf: bytes.prefix(count))
        }
        return data
    }
}

final class TestPendingRequestStore: PendingArticleRequestStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [String: PendingArticleRequest] = [:]
    func load(for accountID: String) throws -> PendingArticleRequest? { lock.withLock { requests[accountID] } }
    func save(_ request: PendingArticleRequest) throws { lock.withLock { requests[request.accountID] = request } }
    func remove(for accountID: String) throws { lock.withLock { _ = requests.removeValue(forKey: accountID) } }
}

private final class RequestRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: URLRequest?
    var request: URLRequest? { lock.withLock { stored } }
    func record(_ request: URLRequest) { lock.withLock { stored = request } }
}

private final class ContractURLProtocol: URLProtocol, @unchecked Sendable {
    static var handler: ((URLRequest) -> (HTTPURLResponse, Data))?
    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let (response, data) = Self.handler?(request) else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
