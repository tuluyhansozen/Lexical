import CryptoKit
import Foundation
import SwiftData

public struct CloudSyncSummary: Sendable, Equatable {
    public var success: Bool
    public var sentRecords: Int
    public var deletedRecords: Int
    public var fetchedRecords: Int
    public var message: String

    public init(
        success: Bool,
        sentRecords: Int = 0,
        deletedRecords: Int = 0,
        fetchedRecords: Int = 0,
        message: String
    ) {
        self.success = success
        self.sentRecords = sentRecords
        self.deletedRecords = deletedRecords
        self.fetchedRecords = fetchedRecords
        self.message = message
    }
}

/// Incremental per-entity sync engine for the `LexicalPrivateV2` zone.
/// Transport-agnostic: production drives it through CloudKit adapters,
/// tests through a fake in-memory database. Merge/replay stays pure and
/// deterministic — events union by `eventId` and word states re-derive from
/// explicit events exactly like the local write path.
public actor CloudSyncEngine: ModelActor {
    public nonisolated let modelContainer: ModelContainer
    public nonisolated let modelExecutor: any ModelExecutor

    private let stateStore: CloudSyncStateStore
    private let resolver: SyncConflictResolver

    public init(
        modelContainer: ModelContainer,
        stateStore: CloudSyncStateStore = .shared,
        resolver: SyncConflictResolver = .init()
    ) {
        self.modelContainer = modelContainer
        self.modelExecutor = DefaultSerialModelExecutor(
            modelContext: ModelContext(modelContainer)
        )
        self.stateStore = stateStore
        self.resolver = resolver
    }

    // MARK: - Sync

    @discardableResult
    public func performSync(
        using client: any CloudDatabaseClient,
        now: Date = Date()
    ) async -> CloudSyncSummary {
        await performSync(using: client, now: now, allowZoneRecovery: true)
    }

    private func performSync(
        using client: any CloudDatabaseClient,
        now: Date,
        allowZoneRecovery: Bool
    ) async -> CloudSyncSummary {
        do {
            try await client.ensureZone()
            let userId = activeUserId()

            await importV1IfNeeded(using: client, userId: userId, now: now)

            let pending = try pendingChanges()
            if !pending.records.isEmpty || !pending.deletions.isEmpty {
                try await client.modifyRecords(
                    saving: pending.records,
                    deletingRecordNames: pending.deletions
                )
                markPushed(pending)
            }

            let changes = try await client.fetchChanges(
                since: stateStore.snapshot.changeToken
            )
            try await apply(changes, userId: userId)
            stateStore.mutate { $0.changeToken = changes.changeToken }

            return CloudSyncSummary(
                success: true,
                sentRecords: pending.records.count,
                deletedRecords: pending.deletions.count,
                fetchedRecords: changes.changedRecords.count,
                message: String(localized: "Sync completed.", bundle: .lexicalCore)
            )
        } catch CloudDatabaseError.zoneNotFound where allowZoneRecovery {
            // A deleted/missing zone means server state is gone: recreate it
            // and re-enqueue every local entity.
            stateStore.mutate { $0.changeToken = nil }
            do {
                try await client.ensureZone()
                try reenqueueAllEntities()
            } catch {
                return CloudSyncSummary(
                    success: false,
                    message: String(localized: "Zone recovery failed: \(error.localizedDescription)", bundle: .lexicalCore)
                )
            }
            return await performSync(
                using: client, now: now, allowZoneRecovery: false
            )
        } catch {
            return CloudSyncSummary(
                success: false,
                message: String(localized: "Sync failed: \(error.localizedDescription)", bundle: .lexicalCore)
            )
        }
    }

    /// Applies changes fetched by a push-driven pipeline (CKSyncEngine)
    /// without advancing the manual change token. Idempotent: events union
    /// by ID, states/profiles merge LWW, and replay is deterministic.
    public func ingest(_ changes: CloudFetchedChanges) async throws {
        try await apply(changes, userId: activeUserId())
    }

    /// The records and deletions currently queued for upload.
    public func queuedChanges() throws -> (records: [CloudRecord], deletions: [String]) {
        let pending = try pendingChanges()
        return (pending.records, pending.deletions)
    }

    /// Marks a queued upload as delivered.
    public func confirmDelivered(
        recordNames: [String],
        deletedRecordNames: [String]
    ) {
        let delivered = Set(recordNames)
        let deleted = Set(deletedRecordNames)
        guard !delivered.isEmpty || !deleted.isEmpty else { return }

        let state = stateStore.snapshot
        var pushedEventIds: Set<String> = []
        var pushedStateKeys: Set<String> = []
        var pushedProfileIds: Set<String> = []
        var pushedTombstones: Set<String> = []

        for eventId in state.dirtyReviewEventIds where delivered.contains(
            CloudRecordCodec.reviewEventRecordName(eventId: eventId)
        ) {
            pushedEventIds.insert(eventId)
        }
        for key in state.dirtyWordStateKeys {
            let components = key.split(separator: "|", maxSplits: 1).map(String.init)
            guard components.count == 2 else { continue }
            if delivered.contains(
                CloudRecordCodec.wordStateRecordName(
                    userId: components[0], lemma: components[1]
                )
            ) {
                pushedStateKeys.insert(key)
            }
        }
        for userId in state.dirtyProfileUserIds where delivered.contains(
            CloudRecordCodec.profileRecordName(userId: userId)
        ) {
            pushedProfileIds.insert(userId)
        }
        for key in state.tombstonedWordStateKeys {
            let components = key.split(separator: "|", maxSplits: 1).map(String.init)
            guard components.count == 2 else { continue }
            if deleted.contains(
                CloudRecordCodec.wordStateRecordName(
                    userId: components[0], lemma: components[1]
                )
            ) {
                pushedTombstones.insert(key)
            }
        }

        stateStore.mutate { state in
            state.dirtyReviewEventIds.subtract(pushedEventIds)
            state.dirtyWordStateKeys.subtract(pushedStateKeys)
            state.dirtyProfileUserIds.subtract(pushedProfileIds)
            state.pushedTombstoneKeys.formUnion(pushedTombstones)
        }
    }

    /// Rebuilds server state after zone loss (called by the push adapter).
    public func recoverFromZoneLoss() throws {
        stateStore.mutate { $0.changeToken = nil }
        try reenqueueAllEntities()
    }

    // MARK: - Pending changes (push side)

    struct PendingChanges {
        var records: [CloudRecord] = []
        var deletions: [String] = []
        var pushedEventIds: [String] = []
        var pushedStateKeys: [String] = []
        var pushedProfileIds: [String] = []
        var pushedTombstoneKeys: [String] = []
    }

    func pendingChanges() throws -> PendingChanges {
        let state = stateStore.snapshot
        var pending = PendingChanges()

        for eventId in state.dirtyReviewEventIds.sorted() {
            let descriptor = FetchDescriptor<ReviewEvent>(
                predicate: #Predicate { $0.eventId == eventId }
            )
            guard let event = try modelContext.fetch(descriptor).first else {
                pending.pushedEventIds.append(eventId)
                continue
            }
            pending.records.append(
                CloudRecordCodec.record(from: SyncReviewEvent(from: event))
            )
            pending.pushedEventIds.append(eventId)
        }

        for key in state.dirtyWordStateKeys.sorted()
        where !state.tombstonedWordStateKeys.contains(key) {
            let descriptor = FetchDescriptor<UserWordState>(
                predicate: #Predicate { $0.userLemmaKey == key }
            )
            guard let wordState = try modelContext.fetch(descriptor).first else {
                pending.pushedStateKeys.append(key)
                continue
            }
            pending.records.append(
                CloudRecordCodec.record(from: SyncUserWordState(from: wordState))
            )
            pending.pushedStateKeys.append(key)
        }

        for userId in state.dirtyProfileUserIds.sorted() {
            let descriptor = FetchDescriptor<UserProfile>(
                predicate: #Predicate { $0.userId == userId }
            )
            guard let profile = try modelContext.fetch(descriptor).first else {
                pending.pushedProfileIds.append(userId)
                continue
            }
            pending.records.append(
                CloudRecordCodec.record(from: SyncUserProfile(from: profile))
            )
            pending.pushedProfileIds.append(userId)
        }

        let unpushedTombstones = state.tombstonedWordStateKeys
            .subtracting(state.pushedTombstoneKeys)
        for key in unpushedTombstones.sorted() {
            let components = key.split(separator: "|", maxSplits: 1).map(String.init)
            guard components.count == 2 else { continue }
            pending.deletions.append(
                CloudRecordCodec.wordStateRecordName(
                    userId: components[0], lemma: components[1]
                )
            )
            pending.pushedTombstoneKeys.append(key)
        }

        return pending
    }

    private func markPushed(_ pending: PendingChanges) {
        stateStore.mutate { state in
            state.dirtyReviewEventIds.subtract(pending.pushedEventIds)
            state.dirtyWordStateKeys.subtract(pending.pushedStateKeys)
            state.dirtyProfileUserIds.subtract(pending.pushedProfileIds)
            state.pushedTombstoneKeys.formUnion(pending.pushedTombstoneKeys)
        }
    }

    func reenqueueAllEntities() throws {
        let events = try modelContext.fetch(FetchDescriptor<ReviewEvent>())
        let states = try modelContext.fetch(FetchDescriptor<UserWordState>())
        let profiles = try modelContext.fetch(FetchDescriptor<UserProfile>())
        stateStore.markAllDirty(
            reviewEventIds: events.map(\.eventId),
            wordStateKeys: states.map(\.userLemmaKey),
            profileUserIds: profiles.map(\.userId)
        )
        stateStore.mutate { $0.pushedTombstoneKeys = [] }
    }

    // MARK: - Applying fetched changes (pull side)

    private func apply(
        _ changes: CloudFetchedChanges,
        userId: String
    ) async throws {
        var incomingEvents: [SyncReviewEvent] = []
        var remoteStates: [SyncUserWordState] = []
        var remoteProfiles: [SyncUserProfile] = []

        for record in changes.changedRecords {
            switch record.recordType {
            case CloudSchema.reviewEventType:
                if let event = CloudRecordCodec.reviewEvent(from: record) {
                    incomingEvents.append(event)
                }
            case CloudSchema.wordStateType:
                if let state = CloudRecordCodec.wordState(from: record) {
                    remoteStates.append(state)
                }
            case CloudSchema.profileType:
                if let profile = CloudRecordCodec.profile(from: record) {
                    remoteProfiles.append(profile)
                }
            default:
                break
            }
        }

        let insertedKeys = try insertUnseenEvents(incomingEvents)
        try applyRemoteStates(remoteStates)
        try applyRemoteProfiles(remoteProfiles)
        try applyRemoteDeletions(changes.deletedRecordNames)
        try modelContext.save()

        for key in insertedKeys.sorted() {
            try await replayWordState(forKey: key)
        }
        try modelContext.save()

        if !incomingEvents.isEmpty || !remoteStates.isEmpty {
            print(
                "CloudSyncEngine: applied \(incomingEvents.count) events, " +
                "\(remoteStates.count) states, \(remoteProfiles.count) profiles, " +
                "\(changes.deletedRecordNames.count) deletions."
            )
        }
    }

    /// Inserts events whose IDs are unseen; returns affected word-state keys.
    private func insertUnseenEvents(
        _ events: [SyncReviewEvent]
    ) throws -> Set<String> {
        guard !events.isEmpty else { return [] }
        var affectedKeys = Set<String>()

        for payload in events {
            let eventId = payload.eventId
            var descriptor = FetchDescriptor<ReviewEvent>(
                predicate: #Predicate { $0.eventId == eventId }
            )
            descriptor.fetchLimit = 1
            guard try modelContext.fetch(descriptor).isEmpty else { continue }

            modelContext.insert(
                ReviewEvent(
                    eventId: payload.eventId,
                    userId: payload.userId,
                    lemma: payload.lemma,
                    grade: payload.grade,
                    reviewDate: payload.reviewDate,
                    durationMs: payload.durationMs,
                    scheduledDays: payload.scheduledDays,
                    reviewState: payload.reviewState,
                    deviceId: payload.deviceId,
                    sourceReviewLogId: payload.sourceReviewLogId
                )
            )
            if ReviewEvent.isExplicitReviewState(payload.reviewState) {
                affectedKeys.insert(
                    UserWordState.makeKey(
                        userId: payload.userId, lemma: payload.lemma
                    )
                )
            }
        }
        return affectedKeys
    }

    private func applyRemoteStates(_ states: [SyncUserWordState]) throws {
        let tombstoned = stateStore.snapshot.tombstonedWordStateKeys
        for payload in states {
            // A locally tombstoned state never resurrects from remote data.
            guard !tombstoned.contains(payload.userLemmaKey) else { continue }

            let key = payload.userLemmaKey
            let descriptor = FetchDescriptor<UserWordState>(
                predicate: #Predicate { $0.userLemmaKey == key }
            )
            if let local = try modelContext.fetch(descriptor).first {
                guard payload.stateUpdatedAt > local.stateUpdatedAt else {
                    continue
                }
                local.statusRawValue = payload.statusRawValue
                local.stability = payload.stability
                local.difficulty = payload.difficulty
                local.retrievability = payload.retrievability
                local.nextReviewDate = payload.nextReviewDate
                local.lastReviewDate = payload.lastReviewDate
                local.reviewCount = payload.reviewCount
                local.lapseCount = payload.lapseCount
                local.stateUpdatedAt = payload.stateUpdatedAt
            } else {
                let created = UserWordState(
                    userId: payload.userId,
                    lemma: payload.lemma,
                    status: payload.status,
                    stability: payload.stability,
                    difficulty: payload.difficulty,
                    retrievability: payload.retrievability,
                    nextReviewDate: payload.nextReviewDate,
                    lastReviewDate: payload.lastReviewDate,
                    reviewCount: payload.reviewCount,
                    lapseCount: payload.lapseCount
                )
                created.stateUpdatedAt = payload.stateUpdatedAt
                modelContext.insert(created)
            }
        }
    }

    private func applyRemoteProfiles(_ profiles: [SyncUserProfile]) throws {
        for payload in profiles {
            let userId = payload.userId
            let descriptor = FetchDescriptor<UserProfile>(
                predicate: #Predicate { $0.userId == userId }
            )
            if let local = try modelContext.fetch(descriptor).first {
                guard payload.stateUpdatedAt > local.stateUpdatedAt else {
                    continue
                }
                local.displayName = payload.displayName
                local.emailRelay = payload.emailRelay
                local.lexicalRank = payload.lexicalRank
                local.interestVector = payload.interestVector
                local.ignoredWords = payload.ignoredWords
                local.easyRatingVelocity = payload.easyRatingVelocity
                local.cycleCount = payload.cycleCount
                local.subscriptionTierRawValue = payload.subscriptionTierRawValue
                local.entitlementSourceRawValue = payload.entitlementSourceRawValue
                local.entitlementUpdatedAt = payload.entitlementUpdatedAt
                local.entitlementExpiresAt = payload.entitlementExpiresAt
                local.fsrsParameterModeRawValue = payload.fsrsParameterModeRawValue
                local.fsrsRequestRetention = payload.fsrsRequestRetention
                local.stateUpdatedAt = payload.stateUpdatedAt
            } else {
                let created = UserProfile(
                    userId: payload.userId,
                    displayName: payload.displayName,
                    emailRelay: payload.emailRelay,
                    lexicalRank: payload.lexicalRank,
                    interestVector: payload.interestVector,
                    ignoredWords: payload.ignoredWords,
                    easyRatingVelocity: payload.easyRatingVelocity,
                    cycleCount: payload.cycleCount
                )
                created.subscriptionTierRawValue = payload.subscriptionTierRawValue
                created.entitlementSourceRawValue = payload.entitlementSourceRawValue
                created.entitlementUpdatedAt = payload.entitlementUpdatedAt
                created.entitlementExpiresAt = payload.entitlementExpiresAt
                created.fsrsParameterModeRawValue = payload.fsrsParameterModeRawValue
                created.fsrsRequestRetention = payload.fsrsRequestRetention
                created.stateUpdatedAt = payload.stateUpdatedAt
                modelContext.insert(created)
            }
        }
    }

    private func applyRemoteDeletions(_ recordNames: [String]) throws {
        guard !recordNames.isEmpty else { return }
        let deleted = Set(recordNames)

        let states = try modelContext.fetch(FetchDescriptor<UserWordState>())
        for state in states {
            let recordName = CloudRecordCodec.wordStateRecordName(
                userId: state.userId, lemma: state.lemma
            )
            if deleted.contains(recordName) {
                let key = state.userLemmaKey
                stateStore.mutate { storeState in
                    storeState.tombstonedWordStateKeys.insert(key)
                    storeState.pushedTombstoneKeys.insert(key)
                    storeState.dirtyWordStateKeys.remove(key)
                }
                modelContext.delete(state)
            }
        }
    }

    /// Re-derives one word state from all of its explicit events, exactly as
    /// the local write path would have, so every device converges.
    private func replayWordState(forKey key: String) async throws {
        let components = key.split(separator: "|", maxSplits: 1).map(String.init)
        guard components.count == 2 else { return }
        let userId = components[0]
        let lemma = components[1]

        guard !stateStore.snapshot.tombstonedWordStateKeys.contains(key) else {
            return
        }

        let eventsDescriptor = FetchDescriptor<ReviewEvent>(
            predicate: #Predicate { event in
                event.userId == userId && event.lemma == lemma
            }
        )
        let events = try modelContext.fetch(eventsDescriptor)
            .map(SyncReviewEvent.init(from:))

        let stateDescriptor = FetchDescriptor<UserWordState>(
            predicate: #Predicate { $0.userLemmaKey == key }
        )
        let localState = try modelContext.fetch(stateDescriptor).first
        let seed = localState.map(SyncUserWordState.init(from:))

        let replayed = await resolver.replayWordState(
            for: key,
            seedState: seed,
            events: events.filter {
                ReviewEvent.isExplicitReviewState($0.reviewState)
            }.sorted { lhs, rhs in
                lhs.reviewDate != rhs.reviewDate
                    ? lhs.reviewDate < rhs.reviewDate
                    : lhs.eventId < rhs.eventId
            },
            personalizedWeights: nil
        )

        if let localState {
            localState.statusRawValue = replayed.statusRawValue
            localState.stability = replayed.stability
            localState.difficulty = replayed.difficulty
            localState.retrievability = replayed.retrievability
            localState.nextReviewDate = replayed.nextReviewDate
            localState.lastReviewDate = replayed.lastReviewDate
            localState.reviewCount = replayed.reviewCount
            localState.lapseCount = replayed.lapseCount
            localState.stateUpdatedAt = replayed.stateUpdatedAt
        } else {
            let created = UserWordState(
                userId: userId,
                lemma: lemma,
                status: replayed.status,
                stability: replayed.stability,
                difficulty: replayed.difficulty,
                retrievability: replayed.retrievability,
                nextReviewDate: replayed.nextReviewDate,
                lastReviewDate: replayed.lastReviewDate,
                reviewCount: replayed.reviewCount,
                lapseCount: replayed.lapseCount
            )
            modelContext.insert(created)
        }
        stateStore.markWordStateDirty(key: key)
    }

    // MARK: - v1 snapshot migration

    func v1RecordName(for userId: String) -> String {
        let encoded = Data(userId.utf8).base64EncodedString()
        let safe = encoded
            .replacingOccurrences(of: "=", with: "")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
        return "sync_\(safe)"
    }

    private func importV1IfNeeded(
        using client: any CloudDatabaseClient,
        userId: String,
        now: Date
    ) async {
        let markerName = CloudRecordCodec.migrationMarkerRecordName(
            userId: userId
        )

        if !stateStore.snapshot.v1ImportCompleted {
            // Another device may already have migrated; the loser observes
            // the marker and skips the initial import.
            let markerExists = (try? await client.fetchRecord(
                recordName: markerName
            )) ?? nil != nil

            if !markerExists {
                await importV1Snapshot(
                    using: client, userId: userId, initial: true
                )
                _ = try? await client.saveIfAbsent(
                    CloudRecordCodec.migrationMarker(
                        userId: userId, importedAt: now
                    )
                )
            }
            stateStore.mutate { $0.v1ImportCompleted = true }
        }

        // Older clients may still write v1 snapshots: keep merging unseen
        // events until no v1 writers remain (enforced app-version policy is
        // an external release decision).
        await importV1Snapshot(using: client, userId: userId, initial: false)
    }

    private func importV1Snapshot(
        using client: any CloudDatabaseClient,
        userId: String,
        initial: Bool
    ) async {
        guard let record = (try? await client.fetchRecord(
            recordName: v1RecordName(for: userId)
        )) ?? nil else {
            return
        }
        guard case .data(let payload)? = record.fields["payload"] else {
            return
        }

        let payloadHash = SHA256.hash(data: payload)
            .map { String(format: "%02x", $0) }
            .joined()
        if !initial, stateStore.snapshot.lastV1SnapshotHash == payloadHash {
            return
        }

        guard let snapshot = try? JSONDecoder().decode(
            SyncSnapshot.self, from: payload
        ) else {
            return
        }

        do {
            // Import is a merge, never an overwrite: events upsert by their
            // stable eventId, tombstoned states are skipped.
            let insertedKeys = try insertUnseenEvents(snapshot.reviewEvents)
            let tombstoned = stateStore.snapshot.tombstonedWordStateKeys
            try applyRemoteStates(
                snapshot.userWordStates.filter {
                    !tombstoned.contains($0.userLemmaKey)
                }
            )
            try applyRemoteProfiles(snapshot.userProfiles)
            try modelContext.save()
            for key in insertedKeys.sorted() {
                try await replayWordState(forKey: key)
            }
            try modelContext.save()
            stateStore.mutate { $0.lastV1SnapshotHash = payloadHash }
            print(
                "CloudSyncEngine: merged v1 snapshot " +
                "(events=\(snapshot.reviewEvents.count), states=\(snapshot.userWordStates.count), initial=\(initial))."
            )
        } catch {
            print("CloudSyncEngine: v1 import failed: \(error)")
        }
    }

    // MARK: - Helpers

    private func activeUserId() -> String {
        let defaults = UserDefaults(
            suiteName: Persistence.appGroupIdentifier
        ) ?? .standard
        return defaults.string(forKey: UserProfile.activeUserDefaultsKey)
            ?? UserProfile.fallbackLocalUserID
    }
}
