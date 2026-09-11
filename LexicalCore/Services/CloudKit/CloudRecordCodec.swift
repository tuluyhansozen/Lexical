import CryptoKit
import Foundation

/// Cloud schema constants for the incremental per-entity sync design.
public enum CloudSchema {
    public static let zoneName = "LexicalPrivateV2"
    public static let schemaVersion = 2

    public static let reviewEventType = "LexicalReviewEventV2"
    public static let wordStateType = "LexicalWordStateV2"
    public static let profileType = "LexicalUserProfileV2"
    public static let ledgerType = "LexicalUsageLedgerV2"
    public static let migrationMarkerType = "LexicalMigrationMarkerV2"
    public static let v1SnapshotType = "LexicalSyncSnapshotV1"
}

/// Transport-neutral record value. The live adapter converts these to
/// CKRecord field values; the fake client stores them as-is.
public enum CloudValue: Sendable, Equatable, Codable {
    case string(String)
    case int(Int)
    case double(Double)
    case date(Date)
    case data(Data)
    case stringList([String])

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var intValue: Int? {
        if case .int(let value) = self { return value }
        return nil
    }

    public var doubleValue: Double? {
        switch self {
        case .double(let value): return value
        case .int(let value): return Double(value)
        default: return nil
        }
    }

    public var dateValue: Date? {
        if case .date(let value) = self { return value }
        return nil
    }

    public var stringListValue: [String]? {
        if case .stringList(let value) = self { return value }
        return nil
    }
}

/// One logical entity as record fields — never a single JSON blob.
public struct CloudRecord: Sendable, Equatable, Codable {
    public let recordName: String
    public let recordType: String
    public var fields: [String: CloudValue]

    public init(
        recordName: String,
        recordType: String,
        fields: [String: CloudValue]
    ) {
        self.recordName = recordName
        self.recordType = recordType
        self.fields = fields
    }
}

/// Deterministic record naming and field mapping. Record names use SHA-256
/// over canonicalized UTF-8 (precomposed Unicode, trimmed, lowercased lemma);
/// Swift's `hashValue`/`Hasher` is forbidden for persisted or transmitted IDs.
public enum CloudRecordCodec {
    // MARK: - Canonical record names

    public static func canonicalUserId(_ userId: String) -> String {
        userId.precomposedStringWithCanonicalMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func canonicalLemma(_ lemma: String) -> String {
        lemma.precomposedStringWithCanonicalMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    public static func sha256Hex(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    public static func reviewEventRecordName(eventId: String) -> String {
        eventId
    }

    public static func wordStateRecordName(userId: String, lemma: String) -> String {
        "ws_" + sha256Hex(
            "\(canonicalUserId(userId))|\(canonicalLemma(lemma))"
        )
    }

    public static func profileRecordName(userId: String) -> String {
        "profile_" + sha256Hex(canonicalUserId(userId))
    }

    public static func ledgerRecordName(userId: String) -> String {
        "ledger_" + sha256Hex(canonicalUserId(userId))
    }

    public static func migrationMarkerRecordName(userId: String) -> String {
        "migrated_" + sha256Hex(canonicalUserId(userId))
    }

    // MARK: - Encoding

    public static func record(from event: SyncReviewEvent) -> CloudRecord {
        var fields: [String: CloudValue] = [
            "schemaVersion": .int(CloudSchema.schemaVersion),
            "updatedAt": .date(event.reviewDate),
            "userId": .string(event.userId),
            "lemma": .string(event.lemma),
            "grade": .int(event.grade),
            "reviewDate": .date(event.reviewDate),
            "durationMs": .int(event.durationMs),
            "scheduledDays": .double(event.scheduledDays),
            "reviewState": .string(event.reviewState),
            "deviceId": .string(event.deviceId),
        ]
        if let sourceReviewLogId = event.sourceReviewLogId {
            fields["sourceReviewLogId"] = .string(sourceReviewLogId.uuidString)
        }
        return CloudRecord(
            recordName: reviewEventRecordName(eventId: event.eventId),
            recordType: CloudSchema.reviewEventType,
            fields: fields
        )
    }

    public static func reviewEvent(from record: CloudRecord) -> SyncReviewEvent? {
        guard record.recordType == CloudSchema.reviewEventType,
              let userId = record.fields["userId"]?.stringValue,
              let lemma = record.fields["lemma"]?.stringValue,
              let grade = record.fields["grade"]?.intValue,
              let reviewDate = record.fields["reviewDate"]?.dateValue,
              let reviewState = record.fields["reviewState"]?.stringValue else {
            return nil
        }
        return SyncReviewEvent(
            eventId: record.recordName,
            userId: userId,
            lemma: lemma,
            grade: grade,
            reviewDate: reviewDate,
            durationMs: record.fields["durationMs"]?.intValue ?? 0,
            scheduledDays: record.fields["scheduledDays"]?.doubleValue ?? 0,
            reviewState: reviewState,
            deviceId: record.fields["deviceId"]?.stringValue ?? "unknown",
            sourceReviewLogId: record.fields["sourceReviewLogId"]?
                .stringValue
                .flatMap(UUID.init(uuidString:))
        )
    }

    public static func record(from state: SyncUserWordState) -> CloudRecord {
        var fields: [String: CloudValue] = [
            "schemaVersion": .int(CloudSchema.schemaVersion),
            "updatedAt": .date(state.stateUpdatedAt),
            "userId": .string(state.userId),
            "lemma": .string(state.lemma),
            "status": .string(state.statusRawValue),
            "stability": .double(state.stability),
            "difficulty": .double(state.difficulty),
            "retrievability": .double(state.retrievability),
            "reviewCount": .int(state.reviewCount),
            "lapseCount": .int(state.lapseCount),
            "createdAt": .date(state.createdAt),
        ]
        if let nextReviewDate = state.nextReviewDate {
            fields["nextReviewDate"] = .date(nextReviewDate)
        }
        if let lastReviewDate = state.lastReviewDate {
            fields["lastReviewDate"] = .date(lastReviewDate)
        }
        return CloudRecord(
            recordName: wordStateRecordName(
                userId: state.userId, lemma: state.lemma
            ),
            recordType: CloudSchema.wordStateType,
            fields: fields
        )
    }

    public static func wordState(from record: CloudRecord) -> SyncUserWordState? {
        guard record.recordType == CloudSchema.wordStateType,
              let userId = record.fields["userId"]?.stringValue,
              let lemma = record.fields["lemma"]?.stringValue,
              let status = record.fields["status"]?.stringValue,
              let updatedAt = record.fields["updatedAt"]?.dateValue else {
            return nil
        }
        return SyncUserWordState(
            userLemmaKey: UserWordState.makeKey(userId: userId, lemma: lemma),
            userId: userId,
            lemma: lemma,
            statusRawValue: status,
            stability: record.fields["stability"]?.doubleValue ?? 0,
            difficulty: record.fields["difficulty"]?.doubleValue ?? 0.3,
            retrievability: record.fields["retrievability"]?.doubleValue ?? 1,
            nextReviewDate: record.fields["nextReviewDate"]?.dateValue,
            lastReviewDate: record.fields["lastReviewDate"]?.dateValue,
            reviewCount: record.fields["reviewCount"]?.intValue ?? 0,
            lapseCount: record.fields["lapseCount"]?.intValue ?? 0,
            stateUpdatedAt: updatedAt,
            createdAt: record.fields["createdAt"]?.dateValue ?? updatedAt
        )
    }

    public static func record(from profile: SyncUserProfile) -> CloudRecord {
        var fields: [String: CloudValue] = [
            "schemaVersion": .int(CloudSchema.schemaVersion),
            "updatedAt": .date(profile.stateUpdatedAt),
            "userId": .string(profile.userId),
            "lexicalRank": .int(profile.lexicalRank),
            "interestVector": .data(
                (try? JSONEncoder().encode(profile.interestVector)) ?? Data()
            ),
            "ignoredWords": .stringList(profile.ignoredWords),
            "easyRatingVelocity": .double(profile.easyRatingVelocity),
            "cycleCount": .int(profile.cycleCount),
            "subscriptionTier": .string(profile.subscriptionTierRawValue),
            "entitlementSource": .string(profile.entitlementSourceRawValue),
            "entitlementUpdatedAt": .date(profile.entitlementUpdatedAt),
            "fsrsParameterMode": .string(profile.fsrsParameterModeRawValue),
            "fsrsRequestRetention": .double(profile.fsrsRequestRetention),
            "createdAt": .date(profile.createdAt),
        ]
        if let displayName = profile.displayName {
            fields["displayName"] = .string(displayName)
        }
        if let emailRelay = profile.emailRelay {
            fields["emailRelay"] = .string(emailRelay)
        }
        if let entitlementExpiresAt = profile.entitlementExpiresAt {
            fields["entitlementExpiresAt"] = .date(entitlementExpiresAt)
        }
        return CloudRecord(
            recordName: profileRecordName(userId: profile.userId),
            recordType: CloudSchema.profileType,
            fields: fields
        )
    }

    public static func profile(from record: CloudRecord) -> SyncUserProfile? {
        guard record.recordType == CloudSchema.profileType,
              let userId = record.fields["userId"]?.stringValue,
              let updatedAt = record.fields["updatedAt"]?.dateValue else {
            return nil
        }
        let interestVector: [String: Double] = {
            guard case .data(let data)? = record.fields["interestVector"],
                  let decoded = try? JSONDecoder().decode(
                      [String: Double].self, from: data
                  ) else {
                return [:]
            }
            return decoded
        }()
        return SyncUserProfile(
            userId: userId,
            displayName: record.fields["displayName"]?.stringValue,
            emailRelay: record.fields["emailRelay"]?.stringValue,
            lexicalRank: record.fields["lexicalRank"]?.intValue ?? 2500,
            interestVector: interestVector,
            ignoredWords: record.fields["ignoredWords"]?.stringListValue ?? [],
            easyRatingVelocity: record.fields["easyRatingVelocity"]?.doubleValue ?? 0,
            cycleCount: record.fields["cycleCount"]?.intValue ?? 0,
            subscriptionTierRawValue: record.fields["subscriptionTier"]?
                .stringValue ?? SubscriptionTier.free.rawValue,
            entitlementSourceRawValue: record.fields["entitlementSource"]?
                .stringValue ?? EntitlementSource.localCache.rawValue,
            entitlementUpdatedAt: record.fields["entitlementUpdatedAt"]?
                .dateValue ?? updatedAt,
            entitlementExpiresAt: record.fields["entitlementExpiresAt"]?.dateValue,
            fsrsParameterModeRawValue: record.fields["fsrsParameterMode"]?
                .stringValue ?? FSRSParameterMode.standard.rawValue,
            fsrsRequestRetention: record.fields["fsrsRequestRetention"]?
                .doubleValue ?? 0.9,
            stateUpdatedAt: updatedAt,
            createdAt: record.fields["createdAt"]?.dateValue ?? updatedAt
        )
    }

    public static func migrationMarker(userId: String, importedAt: Date) -> CloudRecord {
        CloudRecord(
            recordName: migrationMarkerRecordName(userId: userId),
            recordType: CloudSchema.migrationMarkerType,
            fields: [
                "schemaVersion": .int(CloudSchema.schemaVersion),
                "updatedAt": .date(importedAt),
                "userId": .string(userId),
            ]
        )
    }
}
