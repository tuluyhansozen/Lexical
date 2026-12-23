import Foundation

/// The digest and transport must use these exact same bytes, not two JSON encodings.
public enum ArticleRequestEncoding {
    public static func generation(_ payload: ArticleGenerationRequestPayload) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(payload)
    }

    public static func refresh(_ token: String) throws -> Data {
        try object(["refreshToken": token])
    }

    static func object(_ body: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys, .withoutEscapingSlashes])
    }

    static func appleCredential(identityToken: Data, authorizationCode: Data, keyID: String, nonce: String) throws -> Data {
        try object(["identityToken": identityToken.base64EncodedString(),
                    "authorizationCode": authorizationCode.base64EncodedString(),
                    "appAttestKeyId": keyID, "nonce": nonce])
    }
}

// MARK: - Wire types

public struct ArticleGenerationRequestPayload: Codable, Equatable, Sendable {
    public var topics: [String]
    public var targetWords: [String]
    public var reinforcementWords: [String]
    public var stretchWords: [String]
    public var lexicalRank: Int
    public var articleStylePreference: String?
    /// Current verified StoreKit transaction JWS; the backend validates it
    /// with Apple before granting premium quota. Never trusted client-side.
    public var transactionJWS: String?

    public init(
        topics: [String],
        targetWords: [String],
        reinforcementWords: [String] = [],
        stretchWords: [String] = [],
        lexicalRank: Int,
        articleStylePreference: String? = nil,
        transactionJWS: String? = nil
    ) {
        self.topics = topics
        self.targetWords = targetWords
        self.reinforcementWords = reinforcementWords
        self.stretchWords = stretchWords
        self.lexicalRank = lexicalRank
        self.articleStylePreference = articleStylePreference
        self.transactionJWS = transactionJWS
    }
}

public struct BackendQuotaSnapshot: Codable, Equatable, Sendable {
    public var remainingInWindow: Int
    public var windowEndsAt: Date?

    public init(remainingInWindow: Int, windowEndsAt: Date?) {
        self.remainingInWindow = remainingInWindow
        self.windowEndsAt = windowEndsAt
    }
}

public struct ArticleGenerationResult: Codable, Equatable, Sendable {
    public var articleId: UUID
    public var title: String
    public var bodyText: String
    public var targetWords: [String]
    public var quota: BackendQuotaSnapshot

    public init(
        articleId: UUID,
        title: String,
        bodyText: String,
        targetWords: [String],
        quota: BackendQuotaSnapshot
    ) {
        self.articleId = articleId
        self.title = title
        self.bodyText = bodyText
        self.targetWords = targetWords
        self.quota = quota
    }
}

public struct BackendSessionTokens: Codable, Equatable, Sendable {
    public var accessToken: String
    public var accessTokenExpiresAt: Date
    public var refreshToken: String

    public init(
        accessToken: String,
        accessTokenExpiresAt: Date,
        refreshToken: String
    ) {
        self.accessToken = accessToken
        self.accessTokenExpiresAt = accessTokenExpiresAt
        self.refreshToken = refreshToken
    }
}

public enum ArticleBackendError: Error, Equatable {
    case unauthorized              // 401: session invalid/expired beyond refresh
    case attestationRejected       // 403: missing/invalid App Attest assertion
    case conflict                  // 409: concurrent reservation in flight
    case rateLimited(retryAfterSeconds: Int?) // 429
    case quotaExhausted            // 402/429 quota variant
    case serverError(statusCode: Int) // 5xx
    case offline
    case invalidResponse
    case refreshRejected           // refresh token revoked/replayed
}

/// Typed contract with the app-owned article backend. The real transport is
/// HTTPS; tests inject fakes to prove client behavior without a deployment.
public protocol ArticleBackendAPI: Sendable {
    func exchangeAppleCredential(
        identityToken: Data,
        authorizationCode: Data,
        appAttestKeyID: String,
        nonce: String,
        attestation: AppAttestProof
    ) async throws -> BackendSessionTokens

    func refreshSession(
        refreshToken: String,
        assertion: AppAttestProof
    ) async throws -> BackendSessionTokens

    func generateArticle(
        payload: ArticleGenerationRequestPayload,
        accessToken: String,
        idempotencyKey: String,
        assertion: AppAttestProof
    ) async throws -> ArticleGenerationResult

    func deleteAccount(
        accessToken: String,
        assertion: AppAttestProof
    ) async throws

    func attestationChallenge() async throws -> Data
}

// MARK: - HTTPS implementation

/// Production client for the documented backend contract:
///
///   POST   /v1/session            (Sign in with Apple exchange)
///   POST   /v1/session/refresh    (rotating refresh; assertion-bound)
///   POST   /v1/attestation/challenge
///   POST   /v1/article-generations  (Idempotency-Key header; atomic
///                                    reserve+generate; returns article and
///                                    quota snapshot)
///   DELETE /v1/account
///
/// The LLM provider key exists only on the backend; this client sends no
/// API key of any kind.
public struct HTTPArticleBackendAPI: ArticleBackendAPI {
    private let configuration: ArticleServiceConfiguration
    private let session: URLSession

    public init(
        configuration: ArticleServiceConfiguration,
        session: URLSession = .shared
    ) {
        self.configuration = configuration
        self.session = session
    }

    public func exchangeAppleCredential(
        identityToken: Data,
        authorizationCode: Data,
        appAttestKeyID: String,
        nonce: String,
        attestation: AppAttestProof
    ) async throws -> BackendSessionTokens {
        return try await send(
            path: "v1/session",
            method: "POST",
            body: try ArticleRequestEncoding.appleCredential(
                identityToken: identityToken,
                authorizationCode: authorizationCode,
                keyID: appAttestKeyID,
                nonce: nonce
            ),
            headers: attestation.headers,
            decode: BackendSessionTokens.self
        )
    }

    public func refreshSession(
        refreshToken: String,
        assertion: AppAttestProof
    ) async throws -> BackendSessionTokens {
        do {
            return try await send(
                path: "v1/session/refresh",
                method: "POST",
                body: try ArticleRequestEncoding.refresh(refreshToken),
                headers: assertion.headers,
                decode: BackendSessionTokens.self
            )
        } catch ArticleBackendError.unauthorized {
            throw ArticleBackendError.refreshRejected
        }
    }

    public func generateArticle(
        payload: ArticleGenerationRequestPayload,
        accessToken: String,
        idempotencyKey: String,
        assertion: AppAttestProof
    ) async throws -> ArticleGenerationResult {
        return try await send(
            path: "v1/article-generations",
            method: "POST",
            body: try ArticleRequestEncoding.generation(payload),
            headers: assertion.headers.merging([
                "Authorization": "Bearer \(accessToken)",
                "Idempotency-Key": idempotencyKey
            ], uniquingKeysWith: { _, new in new }),
            decode: ArticleGenerationResult.self
        )
    }

    public func deleteAccount(
        accessToken: String,
        assertion: AppAttestProof
    ) async throws {
        _ = try await send(
            path: "v1/account",
            method: "DELETE",
            body: nil,
            headers: assertion.headers.merging([
                "Authorization": "Bearer \(accessToken)"
            ], uniquingKeysWith: { _, new in new }),
            decode: EmptyResponse.self,
            requiredSuccessStatus: 204
        )
    }

    public func attestationChallenge() async throws -> Data {
        struct Challenge: Codable { let challenge: String }
        let response = try await send(
            path: "v1/attestation/challenge",
            method: "POST",
            body: Data("{}".utf8),
            headers: [:],
            decode: Challenge.self
        )
        guard let data = Data(base64Encoded: response.challenge), !data.isEmpty else {
            throw ArticleBackendError.invalidResponse
        }
        return data
    }

    private struct EmptyResponse: Codable {}

    private func send<Response: Decodable>(
        path: String,
        method: String,
        body: Data?,
        headers: [String: String],
        decode: Response.Type,
        requiredSuccessStatus: Int? = nil
    ) async throws -> Response {
        var request = URLRequest(
            url: configuration.baseURL.appendingPathComponent(path)
        )
        request.httpMethod = method
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        request.httpBody = body

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw ArticleBackendError.offline
        }

        guard let http = response as? HTTPURLResponse else {
            throw ArticleBackendError.invalidResponse
        }

        try validateStatus(http, requiredSuccessStatus: requiredSuccessStatus)
        if Response.self == EmptyResponse.self,
           let empty = EmptyResponse() as? Response {
            return empty
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let decoded = try? decoder.decode(Response.self, from: data) else {
            throw ArticleBackendError.invalidResponse
        }
        return decoded
    }

    private func validateStatus(_ http: HTTPURLResponse, requiredSuccessStatus: Int?) throws {
        switch http.statusCode {
        case 200...299:
            if let requiredSuccessStatus, http.statusCode != requiredSuccessStatus {
                throw ArticleBackendError.invalidResponse
            }
        case 401:
            throw ArticleBackendError.unauthorized
        case 402:
            throw ArticleBackendError.quotaExhausted
        case 403:
            throw ArticleBackendError.attestationRejected
        case 409:
            throw ArticleBackendError.conflict
        case 429:
            let quotaScope = http.value(forHTTPHeaderField: "X-Quota-Scope")
            if quotaScope == "window" {
                throw ArticleBackendError.quotaExhausted
            }
            let retryAfter = http.value(forHTTPHeaderField: "Retry-After")
                .flatMap(Int.init)
            throw ArticleBackendError.rateLimited(retryAfterSeconds: retryAfter)
        case 500...599:
            throw ArticleBackendError.serverError(statusCode: http.statusCode)
        default:
            throw ArticleBackendError.invalidResponse
        }
    }
}
