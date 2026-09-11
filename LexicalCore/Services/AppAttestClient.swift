import CryptoKit
import Foundation
#if canImport(DeviceCheck)
    import DeviceCheck
#endif

public enum AppAttestError: Error, Equatable {
    case unsupported
    case keyGenerationFailed
    case assertionFailed
}

/// Challenge and key ID let the server locate and consume the one-use challenge.
/// They are public proof metadata, not a substitute for verifying the assertion.
public struct AppAttestProof: Sendable, Equatable {
    public let keyID: String
    public let challenge: Data
    public let assertion: Data

    public init(keyID: String, challenge: Data, assertion: Data) {
        self.keyID = keyID
        self.challenge = challenge
        self.assertion = assertion
    }

    var headers: [String: String] {
        ["X-App-Attest-Key-ID": keyID,
         "X-App-Attest-Challenge": challenge.base64EncodedString(),
         "X-App-Attest-Assertion": assertion.base64EncodedString()]
    }
}

/// App Attest seam. Debug simulator tests inject a fake; Release constructs
/// only the DeviceCheck-backed client — there is no production bypass.
public protocol AppAttestClientProtocol: Sendable {
    func generateKey() async throws -> String
    func attestKey(keyID: String, clientDataHash: Data) async throws -> Data
    func generateAssertion(keyID: String, clientDataHash: Data) async throws -> Data
}

public struct DeviceCheckAppAttestClient: AppAttestClientProtocol {
    public init() {}

    public func generateKey() async throws -> String {
        #if canImport(DeviceCheck) && !targetEnvironment(simulator)
            guard DCAppAttestService.shared.isSupported else {
                throw AppAttestError.unsupported
            }
            return try await DCAppAttestService.shared.generateKey()
        #else
            throw AppAttestError.unsupported
        #endif
    }

    public func attestKey(keyID: String, clientDataHash: Data) async throws -> Data {
        #if canImport(DeviceCheck) && !targetEnvironment(simulator)
            guard DCAppAttestService.shared.isSupported else {
                throw AppAttestError.unsupported
            }
            return try await DCAppAttestService.shared.attestKey(
                keyID, clientDataHash: clientDataHash
            )
        #else
            throw AppAttestError.unsupported
        #endif
    }

    public func generateAssertion(keyID: String, clientDataHash: Data) async throws -> Data {
        #if canImport(DeviceCheck) && !targetEnvironment(simulator)
            guard DCAppAttestService.shared.isSupported else {
                throw AppAttestError.unsupported
            }
            return try await DCAppAttestService.shared.generateAssertion(
                keyID, clientDataHash: clientDataHash
            )
        #else
            throw AppAttestError.unsupported
        #endif
    }
}

public enum AppAttestDigest {
    /// The assertion signs the server challenge plus request-body digest.
    public static func clientDataHash(challenge: Data, requestBody: Data) -> Data {
        var combined = challenge
        combined.append(Data(SHA256.hash(data: requestBody)))
        return Data(SHA256.hash(data: combined))
    }
}
