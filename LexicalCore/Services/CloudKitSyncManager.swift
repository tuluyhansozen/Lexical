import CloudKit
import Foundation
import Security
import SwiftData

public struct CloudKitEnvironmentReport: Sendable {
    public let canSync: Bool
    public let isSimulator: Bool
    public let hasEntitlement: Bool
    public let accountStatus: CKAccountStatus?
    public let message: String

    public init(
        canSync: Bool,
        isSimulator: Bool,
        hasEntitlement: Bool,
        accountStatus: CKAccountStatus?,
        message: String
    ) {
        self.canSync = canSync
        self.isSimulator = isSimulator
        self.hasEntitlement = hasEntitlement
        self.accountStatus = accountStatus
        self.message = message
    }
}

/// CloudKit-facing service for the incremental V2 sync design. Owns
/// environment validation, the live database transport, and the push-driven
/// CKSyncEngine pipeline; all merge/replay logic lives in `CloudSyncEngine`.
/// Runtime CloudKit behavior cannot be exercised without a provisioned
/// signing identity, so device verification remains a Task 26 gate.
/// What Settings shows for iCloud sync. Derived, never guessed.
public enum CloudSyncStatus: Equatable, Sendable {
    case synced
    case syncing
    case signedOut
    case unavailable(String)
    case error(String)

    public static func resolve(
        report: CloudKitEnvironmentReport,
        lastSummary: CloudSyncSummary?,
        isSyncing: Bool
    ) -> CloudSyncStatus {
        if report.accountStatus == .noAccount { return .signedOut }
        guard report.canSync else { return .unavailable(report.message) }
        if isSyncing { return .syncing }
        guard let lastSummary else { return .synced }
        return lastSummary.success ? .synced : .error(lastSummary.message)
    }

    public var title: String {
        switch self {
        case .synced: return String(localized: "Synced", bundle: .lexicalCore)
        case .syncing: return String(localized: "Syncing", bundle: .lexicalCore)
        case .signedOut: return String(localized: "Signed out of iCloud", bundle: .lexicalCore)
        case .unavailable: return String(localized: "Unavailable", bundle: .lexicalCore)
        case .error: return String(localized: "Error", bundle: .lexicalCore)
        }
    }

    public var detail: String? {
        switch self {
        case .unavailable(let message), .error(let message): return message
        case .synced, .syncing, .signedOut: return nil
        }
    }
}

public actor CloudKitSyncManager {
    public static let shared = CloudKitSyncManager()

    private var syncEngine: CloudSyncEngine?
    private var pushAdapter: CloudKitSyncEngineAdapter?

    public init() {}

    /// Starts the push-driven CKSyncEngine early in app launch and runs one
    /// manual sync as the foreground fallback.
    @discardableResult
    public func start() async -> CloudSyncSummary {
        let environment = await validateRuntimeEnvironment()
        guard environment.canSync else {
            return CloudSyncSummary(
                success: false,
                message: String(localized: "Sync skipped: \(environment.message)", bundle: .lexicalCore)
            )
        }

        let engine = engineInstance()
        if pushAdapter == nil {
            pushAdapter = CloudKitSyncEngineAdapter(
                core: engine,
                stateStore: .shared
            )
            pushAdapter?.start()
        }
        return await syncNow()
    }

    /// Manual/foreground sync: pushes queued changes and pulls increments.
    @discardableResult
    public func syncNow() async -> CloudSyncSummary {
        let environment = await validateRuntimeEnvironment()
        guard environment.canSync else {
            return CloudSyncSummary(
                success: false,
                message: String(localized: "Sync skipped: \(environment.message)", bundle: .lexicalCore)
            )
        }
        let client = CloudKitLiveDatabaseClient()
        return await engineInstance().performSync(using: client)
    }

    private func engineInstance() -> CloudSyncEngine {
        if let syncEngine {
            return syncEngine
        }
        let engine = CloudSyncEngine(
            modelContainer: Persistence.sharedModelContainer
        )
        syncEngine = engine
        return engine
    }

    // MARK: - Environment validation

    public func validateRuntimeEnvironment() async -> CloudKitEnvironmentReport {
        #if targetEnvironment(simulator)
        return CloudKitEnvironmentReport(
            canSync: false,
            isSimulator: true,
            hasEntitlement: false,
            accountStatus: nil,
            message: String(localized: "CloudKit sync is unavailable on Simulator builds.", bundle: .lexicalCore)
        )
        #else
        guard Self.hasCloudKitEntitlement() else {
            return CloudKitEnvironmentReport(
                canSync: false,
                isSimulator: false,
                hasEntitlement: false,
                accountStatus: nil,
                message: String(localized: "CloudKit entitlement is missing from this build.", bundle: .lexicalCore)
            )
        }

        do {
            let status = try await fetchAccountStatus()
            if status == .available {
                return CloudKitEnvironmentReport(
                    canSync: true,
                    isSimulator: false,
                    hasEntitlement: true,
                    accountStatus: status,
                    message: String(localized: "CloudKit environment validated.", bundle: .lexicalCore)
                )
            }
            return CloudKitEnvironmentReport(
                canSync: false,
                isSimulator: false,
                hasEntitlement: true,
                accountStatus: status,
                message: String(localized: "CloudKit account status is \(statusDescription(status)).", bundle: .lexicalCore)
            )
        } catch {
            return CloudKitEnvironmentReport(
                canSync: false,
                isSimulator: false,
                hasEntitlement: true,
                accountStatus: nil,
                message: String(localized: "CloudKit account status check failed: \(error.localizedDescription)", bundle: .lexicalCore)
            )
        }
        #endif
    }

    static func hasCloudKitEntitlement() -> Bool {
        #if targetEnvironment(simulator)
        return false
        #elseif os(macOS)
        guard let task = SecTaskCreateFromSelf(nil) else {
            return false
        }
        let cloudKitServices = SecTaskCopyValueForEntitlement(
            task,
            "com.apple.developer.icloud-services" as CFString,
            nil
        ) as? [String]
        let containers = SecTaskCopyValueForEntitlement(
            task,
            "com.apple.developer.icloud-container-identifiers" as CFString,
            nil
        ) as? [String]
        return cloudKitEntitlementEnabled(
            cloudKitServices: cloudKitServices,
            containers: containers
        )
        #elseif os(iOS)
        guard let entitlements = mobileProvisionEntitlements() else {
            print("CloudKitSyncManager: embedded.mobileprovision missing or unreadable. Sync disabled.")
            return false
        }

        return cloudKitEntitlementEnabled(
            cloudKitServices: entitlementStringArray(
                key: "com.apple.developer.icloud-services",
                from: entitlements
            ),
            containers: entitlementStringArray(
                key: "com.apple.developer.icloud-container-identifiers",
                from: entitlements
            )
        )
        #else
        return false
        #endif
    }

    static func cloudKitEntitlementEnabled(
        cloudKitServices: [String]?,
        containers: [String]?
    ) -> Bool {
        let hasCloudKitService = cloudKitServices?.contains("CloudKit") ?? false
        let hasContainer = !(containers?.isEmpty ?? true)
        return hasCloudKitService && hasContainer
    }

    #if os(iOS)
    private static func mobileProvisionEntitlements() -> [String: Any]? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let content = String(data: data, encoding: .ascii) ?? String(data: data, encoding: .utf8),
              let plistStart = content.range(of: "<plist"),
              let plistEnd = content.range(of: "</plist>") else {
            return nil
        }

        let plistText = String(content[plistStart.lowerBound...plistEnd.upperBound])
        guard let plistData = plistText.data(using: .utf8),
              let plistObject = try? PropertyListSerialization.propertyList(from: plistData, format: nil),
              let profile = plistObject as? [String: Any],
              let entitlements = profile["Entitlements"] as? [String: Any] else {
            return nil
        }

        return entitlements
    }

    private static func entitlementStringArray(
        key: String,
        from entitlements: [String: Any]
    ) -> [String]? {
        if let values = entitlements[key] as? [String] {
            return values
        }
        if let values = entitlements[key] as? [Any] {
            return values.compactMap { $0 as? String }
        }
        return nil
    }
    #endif

    private func fetchAccountStatus() async throws -> CKAccountStatus {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<CKAccountStatus, Error>) in
            CKContainer.default().accountStatus { status, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                continuation.resume(returning: status)
            }
        }
    }

    private func statusDescription(_ status: CKAccountStatus) -> String {
        switch status {
        case .available:
            return "available"
        case .noAccount:
            return "noAccount"
        case .restricted:
            return "restricted"
        case .couldNotDetermine:
            return "couldNotDetermine"
        case .temporarilyUnavailable:
            return "temporarilyUnavailable"
        @unknown default:
            return "unknown"
        }
    }
}

// MARK: - Live transport

/// CKDatabase-backed transport for manual/foreground syncs and migration
/// record access.
public struct CloudKitLiveDatabaseClient: CloudDatabaseClient {
    private var database: CKDatabase {
        CKContainer.default().privateCloudDatabase
    }

    private var zoneID: CKRecordZone.ID {
        CKRecordZone.ID(zoneName: CloudSchema.zoneName)
    }

    public init() {}

    public func ensureZone() async throws {
        do {
            _ = try await database.recordZone(for: zoneID)
        } catch let error as CKError where error.code == .zoneNotFound || error.code == .userDeletedZone {
            _ = try await database.save(CKRecordZone(zoneID: zoneID))
        }
    }

    public func modifyRecords(
        saving: [CloudRecord],
        deletingRecordNames: [String]
    ) async throws {
        let records = saving.map { makeCKRecord(from: $0) }
        let deletions = deletingRecordNames.map {
            CKRecord.ID(recordName: $0, zoneID: zoneID)
        }
        do {
            _ = try await database.modifyRecords(
                saving: records,
                deleting: deletions,
                savePolicy: .changedKeys
            )
        } catch let error as CKError where error.code == .zoneNotFound || error.code == .userDeletedZone {
            throw CloudDatabaseError.zoneNotFound
        }
    }

    public func fetchChanges(since token: String?) async throws -> CloudFetchedChanges {
        let serverToken = token
            .flatMap { Data(base64Encoded: $0) }
            .flatMap { try? NSKeyedUnarchiver.unarchivedObject(
                ofClass: CKServerChangeToken.self, from: $0
            ) }

        do {
            let changes = try await database.recordZoneChanges(
                inZoneWith: zoneID,
                since: serverToken
            )
            let changed = changes.modificationResultsByID.compactMap { _, result -> CloudRecord? in
                guard let record = try? result.get().record else { return nil }
                return makeCloudRecord(from: record)
            }
            let deleted = changes.deletions.map(\.recordID.recordName)
            let newTokenData = try? NSKeyedArchiver.archivedData(
                withRootObject: changes.changeToken,
                requiringSecureCoding: true
            )
            return CloudFetchedChanges(
                changedRecords: changed,
                deletedRecordNames: deleted,
                changeToken: newTokenData?.base64EncodedString() ?? token
            )
        } catch let error as CKError where error.code == .zoneNotFound
            || error.code == .userDeletedZone
            || error.code == .changeTokenExpired {
            throw CloudDatabaseError.zoneNotFound
        }
    }

    public func fetchRecord(recordName: String) async throws -> CloudRecord? {
        // v1 snapshot records live in the default zone; V2 records live in
        // the custom zone.
        let candidateIDs = [
            CKRecord.ID(recordName: recordName, zoneID: zoneID),
            CKRecord.ID(recordName: recordName)
        ]
        for recordID in candidateIDs {
            do {
                let record = try await database.record(for: recordID)
                return makeCloudRecord(from: record)
            } catch let error as CKError where error.code == .unknownItem || error.code == .zoneNotFound {
                continue
            }
        }
        return nil
    }

    public func saveIfAbsent(_ record: CloudRecord) async throws -> Bool {
        do {
            _ = try await database.modifyRecords(
                saving: [makeCKRecord(from: record)],
                deleting: [],
                savePolicy: .ifServerRecordUnchanged
            )
            return true
        } catch let error as CKError where error.code == .serverRecordChanged {
            return false
        }
    }

    // MARK: CKRecord translation

    func makeCKRecord(from record: CloudRecord) -> CKRecord {
        let ckRecord = CKRecord(
            recordType: record.recordType,
            recordID: CKRecord.ID(recordName: record.recordName, zoneID: zoneID)
        )
        for (key, value) in record.fields {
            switch value {
            case .string(let string):
                ckRecord[key] = string as CKRecordValue
            case .int(let int):
                ckRecord[key] = int as CKRecordValue
            case .double(let double):
                ckRecord[key] = double as CKRecordValue
            case .date(let date):
                ckRecord[key] = date as CKRecordValue
            case .data(let data):
                ckRecord[key] = data as CKRecordValue
            case .stringList(let list):
                ckRecord[key] = list as CKRecordValue
            }
        }
        return ckRecord
    }

    func makeCloudRecord(from ckRecord: CKRecord) -> CloudRecord {
        var fields: [String: CloudValue] = [:]
        for key in ckRecord.allKeys() {
            switch ckRecord[key] {
            case let value as String:
                fields[key] = .string(value)
            case let value as Date:
                fields[key] = .date(value)
            case let value as Data:
                fields[key] = .data(value)
            case let value as [String]:
                fields[key] = .stringList(value)
            case let value as Int:
                fields[key] = .int(value)
            case let value as Double:
                fields[key] = .double(value)
            case let value as NSNumber:
                fields[key] = .double(value.doubleValue)
            default:
                break
            }
        }
        return CloudRecord(
            recordName: ckRecord.recordID.recordName,
            recordType: ckRecord.recordType,
            fields: fields
        )
    }
}

// MARK: - Push-driven pipeline

/// Starts one CKSyncEngine for the private database. Its delegate supplies
/// pending record-zone changes from the sync core's queue and applies
/// fetched changes back through the same idempotent ingest path, so the
/// push-driven and manual pipelines cannot diverge.
public final class CloudKitSyncEngineAdapter: NSObject, CKSyncEngineDelegate, @unchecked Sendable {
    private let core: CloudSyncEngine
    private let stateStore: CloudSyncStateStore
    private var engine: CKSyncEngine?

    public init(core: CloudSyncEngine, stateStore: CloudSyncStateStore) {
        self.core = core
        self.stateStore = stateStore
        super.init()
    }

    public func start() {
        let savedState = stateStore.snapshot.engineStateData.flatMap {
            try? JSONDecoder().decode(
                CKSyncEngine.State.Serialization.self, from: $0
            )
        }
        var configuration = CKSyncEngine.Configuration(
            database: CKContainer.default().privateCloudDatabase,
            stateSerialization: savedState,
            delegate: self
        )
        configuration.automaticallySync = true
        engine = CKSyncEngine(configuration)
    }

    /// Queues the core's dirty entities into the sync engine so it can
    /// schedule uploads.
    public func notifyLocalChanges() async {
        guard let engine else { return }
        guard let queued = try? await core.queuedChanges() else { return }
        let zoneID = CKRecordZone.ID(zoneName: CloudSchema.zoneName)
        let saves: [CKSyncEngine.PendingRecordZoneChange] = queued.records.map {
            .saveRecord(CKRecord.ID(recordName: $0.recordName, zoneID: zoneID))
        }
        let deletes: [CKSyncEngine.PendingRecordZoneChange] = queued.deletions.map {
            .deleteRecord(CKRecord.ID(recordName: $0, zoneID: zoneID))
        }
        engine.state.add(pendingRecordZoneChanges: saves + deletes)
    }

    public func handleEvent(
        _ event: CKSyncEngine.Event,
        syncEngine: CKSyncEngine
    ) async {
        switch event {
        case .stateUpdate(let stateUpdate):
            let data = try? JSONEncoder().encode(stateUpdate.stateSerialization)
            stateStore.mutate { $0.engineStateData = data }

        case .fetchedDatabaseChanges(let changes):
            for deletion in changes.deletions
            where deletion.zoneID.zoneName == CloudSchema.zoneName {
                try? await core.recoverFromZoneLoss()
                await notifyLocalChanges()
            }

        case .fetchedRecordZoneChanges(let changes):
            let client = CloudKitLiveDatabaseClient()
            let fetched = CloudFetchedChanges(
                changedRecords: changes.modifications.map {
                    client.makeCloudRecord(from: $0.record)
                },
                deletedRecordNames: changes.deletions.map {
                    $0.recordID.recordName
                },
                changeToken: nil
            )
            try? await core.ingest(fetched)

        case .sentRecordZoneChanges(let sent):
            await core.confirmDelivered(
                recordNames: sent.savedRecords.map(\.recordID.recordName),
                deletedRecordNames: sent.deletedRecordIDs.map(\.recordName)
            )
            // Failed saves stay queued; the next batch resends them.
            if !sent.failedRecordSaves.isEmpty {
                await notifyLocalChanges()
            }

        // Only record-zone changes are sent, so database-level send results
        // carry nothing to reconcile.
        case .accountChange, .willFetchChanges, .didFetchChanges,
             .willSendChanges, .didSendChanges, .willFetchRecordZoneChanges,
             .didFetchRecordZoneChanges, .sentDatabaseChanges:
            break

        @unknown default:
            break
        }
    }

    public func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext,
        syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let scope = context.options.scope
        let pending = syncEngine.state.pendingRecordZoneChanges.filter {
            scope.contains($0)
        }
        guard !pending.isEmpty else { return nil }

        guard let queued = try? await core.queuedChanges() else { return nil }
        let client = CloudKitLiveDatabaseClient()
        let recordsByName = Dictionary(
            uniqueKeysWithValues: queued.records.map {
                ($0.recordName, client.makeCKRecord(from: $0))
            }
        )

        return await CKSyncEngine.RecordZoneChangeBatch(
            pendingChanges: pending
        ) { recordID in
            recordsByName[recordID.recordName]
        }
    }
}
