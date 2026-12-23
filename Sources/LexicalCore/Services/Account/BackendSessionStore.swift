import Foundation
import Security
import CryptoKit

/// Access credentials live only in memory. Encoding persists the Apple subject
/// needed for credential-state checks, rotating refresh token, and attestation key.
public struct BackendSession: Codable, Equatable, Sendable {
    public var appleUserID: String
    public var accessToken: String = ""
    public var accessTokenExpiresAt: Date = .distantPast
    public var refreshToken: String
    public var appAttestKeyID: String

    private enum CodingKeys: String, CodingKey {
        case appleUserID, refreshToken, appAttestKeyID
    }

    public init(
        appleUserID: String,
        accessToken: String,
        accessTokenExpiresAt: Date,
        refreshToken: String,
        appAttestKeyID: String
    ) {
        self.appleUserID = appleUserID
        self.accessToken = accessToken
        self.accessTokenExpiresAt = accessTokenExpiresAt
        self.refreshToken = refreshToken
        self.appAttestKeyID = appAttestKeyID
    }

    public func isAccessTokenExpired(now: Date = Date()) -> Bool {
        now >= accessTokenExpiresAt
    }
}

public protocol BackendSessionStoring: Sendable {
    func load() -> BackendSession?
    func save(_ session: BackendSession) throws
    func clear()
    /// Atomic compare-and-swap prevents a suspended request restoring or clearing another session.
    func replace(ifCurrent expected: BackendSession?, with updated: BackendSession?) throws -> Bool
}

/// Keychain-backed store: the backend refresh token and App Attest key ID
/// live in the Keychain, never in UserDefaults.
public final class KeychainBackendSessionStore: BackendSessionStoring, @unchecked Sendable {
    // Every instance addresses the same Keychain item. Share the lock and the
    // ephemeral access credential so compare-and-swap remains atomic in process.
    private static let sharedLock = NSRecursiveLock()
    private static var cachedSession: BackendSession?
    private var lock: NSRecursiveLock { Self.sharedLock }
    private let service = "com.lexical.backend-session"
    private let account = "default"

    public init() {}

    public func load() -> BackendSession? {
        lock.lock()
        defer { lock.unlock() }
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else {
            return nil
        }
        guard let durable = try? JSONDecoder().decode(BackendSession.self, from: data) else { return nil }
        if let cached = Self.cachedSession,
           cached.appleUserID == durable.appleUserID,
           cached.refreshToken == durable.refreshToken,
           cached.appAttestKeyID == durable.appAttestKeyID {
            return cached
        }
        Self.cachedSession = durable
        return durable
    }

    public func save(_ session: BackendSession) throws {
        lock.lock()
        defer { lock.unlock() }
        let data = try JSONEncoder().encode(session)
        var query = baseQuery
        let attributes: [String: Any] = [kSecValueData as String: data]

        let status = SecItemUpdate(
            query as CFDictionary, attributes as CFDictionary
        )
        if status == errSecItemNotFound {
            query[kSecValueData as String] = data
            query[kSecAttrAccessible as String] =
                kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(query as CFDictionary, nil)
            guard addStatus == errSecSuccess else {
                throw NSError(
                    domain: NSOSStatusErrorDomain, code: Int(addStatus)
                )
            }
        } else if status != errSecSuccess {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        Self.cachedSession = session
    }

    public func clear() {
        lock.lock()
        defer { lock.unlock() }
        let status = SecItemDelete(baseQuery as CFDictionary)
        if status == errSecSuccess || status == errSecItemNotFound { Self.cachedSession = nil }
    }

    public func replace(ifCurrent expected: BackendSession?, with updated: BackendSession?) throws -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard load() == expected else { return false }
        if let updated {
            try save(updated)
        } else {
            let status = SecItemDelete(baseQuery as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
            }
            Self.cachedSession = nil
        }
        return true
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}

/// Test/preview store.
public final class InMemoryBackendSessionStore: BackendSessionStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var session: BackendSession?

    public init(session: BackendSession? = nil) {
        self.session = session
    }

    public func load() -> BackendSession? {
        lock.lock()
        defer { lock.unlock() }
        return session
    }

    public func save(_ session: BackendSession) throws {
        lock.lock()
        defer { lock.unlock() }
        self.session = session
    }

    public func clear() {
        lock.lock()
        defer { lock.unlock() }
        session = nil
    }

    public func replace(ifCurrent expected: BackendSession?, with updated: BackendSession?) throws -> Bool {
        lock.withLock {
            guard session == expected else { return false }
            session = updated
            return true
        }
    }
}

public struct PendingArticleRequest: Codable, Equatable, Sendable {
    public let accountID: String
    public let payload: ArticleGenerationRequestPayload
    public let idempotencyKey: String
}

public protocol PendingArticleRequestStoring: Sendable {
    func load(for accountID: String) throws -> PendingArticleRequest?
    func save(_ request: PendingArticleRequest) throws
    func remove(for accountID: String) throws
}

/// Persists the immutable request before sending it. A retry after a timeout,
/// relaunch, changing targets, or renewed StoreKit proof is still the same request.
@MainActor
public final class ArticleGenerationRequestJournal {
    private let store: any PendingArticleRequestStoring

    public init(store: any PendingArticleRequestStoring = KeychainPendingArticleRequestStore()) {
        self.store = store
    }

    public func request(accountID: String, payload: ArticleGenerationRequestPayload) throws -> PendingArticleRequest {
        if let pending = try store.load(for: accountID) {
            guard pending.accountID == accountID else { throw ArticleGenerationError.serviceUnavailable }
            return pending
        }
        let pending = PendingArticleRequest(accountID: accountID, payload: payload, idempotencyKey: UUID().uuidString)
        try store.save(pending)
        return pending
    }

    public func finish(_ request: PendingArticleRequest) throws {
        guard try store.load(for: request.accountID) == request else { return }
        try store.remove(for: request.accountID)
    }

    public func recordFailure(_ error: ArticleGenerationError, for request: PendingArticleRequest) throws {
        // Contract: quota rejection occurs before a slot is reserved. A later
        // purchase or quota reset may therefore start a fresh request safely.
        if error == .quotaExhausted { try finish(request) }
    }
}

/// The request includes purchase proof and learning targets, so keep it in
/// this-device-only Keychain storage rather than defaults or diagnostic logs.
public struct KeychainPendingArticleRequestStore: PendingArticleRequestStoring {
    public init() {}

    public func load(for accountID: String) throws -> PendingArticleRequest? {
        var query = query(for: accountID)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        try check(status)
        guard let data = result as? Data else { throw ArticleGenerationError.serviceUnavailable }
        return try JSONDecoder().decode(PendingArticleRequest.self, from: data)
    }

    public func save(_ request: PendingArticleRequest) throws {
        let data = try JSONEncoder().encode(request)
        var query = query(for: request.accountID)
        let status = SecItemUpdate(query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            query[kSecValueData as String] = data
            query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            try check(SecItemAdd(query as CFDictionary, nil))
        } else { try check(status) }
    }

    public func remove(for accountID: String) throws {
        let status = SecItemDelete(query(for: accountID) as CFDictionary)
        if status != errSecItemNotFound { try check(status) }
    }

    private func query(for accountID: String) -> [String: Any] {
        let digest = SHA256.hash(data: Data(accountID.utf8)).map { String(format: "%02x", $0) }.joined()
        return [kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "com.lexical.pending-article-request",
                kSecAttrAccount as String: digest]
    }

    private func check(_ status: OSStatus) throws {
        guard status == errSecSuccess else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}
