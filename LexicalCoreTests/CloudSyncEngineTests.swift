import Foundation
import LexicalCore
import SwiftData
import XCTest

// MARK: - Fake database

private final class FakeCloudDatabase: CloudDatabaseClient, @unchecked Sendable {
    struct ModifyCall: Equatable {
        let saved: [String]
        let deleted: [String]
    }

    private let lock = NSLock()
    private(set) var zoneExists = false
    private(set) var zoneGeneration = 0
    private(set) var records: [String: CloudRecord] = [:]
    private(set) var changeLog: [(name: String, deleted: Bool)] = []
    private(set) var modifyCalls: [ModifyCall] = []

    func ensureZone() async throws {
        lock.withLock {
            if !zoneExists {
                zoneExists = true
                zoneGeneration += 1
            }
        }
    }

    func deleteZone() {
        lock.lock()
        defer { lock.unlock() }
        zoneExists = false
        records = [:]
        changeLog = []
    }

    func modifyRecords(
        saving: [CloudRecord],
        deletingRecordNames: [String]
    ) async throws {
        try lock.withLock {
            guard zoneExists else { throw CloudDatabaseError.zoneNotFound }
            for record in saving {
                records[record.recordName] = record
                changeLog.append((record.recordName, false))
            }
            for name in deletingRecordNames {
                records.removeValue(forKey: name)
                changeLog.append((name, true))
            }
            modifyCalls.append(
                ModifyCall(
                    saved: saving.map(\.recordName),
                    deleted: deletingRecordNames
                )
            )
        }
    }

    func fetchChanges(since token: String?) async throws -> CloudFetchedChanges {
        try lock.withLock {
            guard zoneExists else { throw CloudDatabaseError.zoneNotFound }
            // A token from an earlier zone incarnation is expired — CloudKit
            // reports this as changeTokenExpired, surfaced as zone loss.
            var start = 0
            if let token {
                let parts = token.split(separator: ":").map(String.init)
                guard parts.count == 2,
                      Int(parts[0]) == zoneGeneration,
                      let index = Int(parts[1]) else {
                    throw CloudDatabaseError.zoneNotFound
                }
                start = index
            }
            let slice = start < changeLog.count
                ? Array(changeLog[start...])
                : []

            var changedNames: [String] = []
            var deletedNames: [String] = []
            for entry in slice {
                if entry.deleted {
                    deletedNames.append(entry.name)
                } else if records[entry.name] != nil {
                    changedNames.append(entry.name)
                }
            }
            return CloudFetchedChanges(
                changedRecords: changedNames.uniqued().compactMap { records[$0] },
                deletedRecordNames: deletedNames.uniqued(),
                changeToken: "\(zoneGeneration):\(changeLog.count)"
            )
        }
    }

    func fetchRecord(recordName: String) async throws -> CloudRecord? {
        lock.withLock {
            return records[recordName]
        }
    }

    func saveIfAbsent(_ record: CloudRecord) async throws -> Bool {
        lock.withLock {
            guard records[record.recordName] == nil else { return false }
            records[record.recordName] = record
            changeLog.append((record.recordName, false))
            return true
        }
    }

    func seedRecord(_ record: CloudRecord) {
        lock.lock()
        defer { lock.unlock() }
        records[record.recordName] = record
        changeLog.append((record.recordName, false))
    }
}

private extension Array where Element == String {
    func uniqued() -> [String] {
        var seen = Set<String>()
        return filter { seen.insert($0).inserted }
    }
}

// MARK: - Tests

final class CloudSyncEngineTests: XCTestCase {
    private let userId = UserProfile.fallbackLocalUserID

    // MARK: Record naming

    func testRecordNamesUseCanonicalSHA256() {
        // Decomposed é and trailing spaces canonicalize before hashing;
        // expected digests are pinned so record names can never drift
        // between processes or releases.
        let lemma = "Re\u{0301}silient  "
        XCTAssertEqual(
            CloudRecordCodec.wordStateRecordName(
                userId: "local.default.user", lemma: lemma
            ),
            "ws_68f3c3890c4c2afe20869317604c5cf0c5d3149063777bc29e831ffc4db5d216"
        )
        XCTAssertEqual(
            CloudRecordCodec.profileRecordName(userId: "local.default.user"),
            "profile_9c793e8bfe681045265911dcb3e1de6c558a6a57d1e184e12a4935bc84034d97"
        )
        XCTAssertEqual(
            CloudRecordCodec.reviewEventRecordName(eventId: "evt-1"), "evt-1"
        )
    }

    func testCodecRoundTripsEntitiesAsFields() {
        let event = SyncReviewEvent(
            eventId: "evt-9",
            userId: userId,
            lemma: "resilient",
            grade: 2,
            reviewDate: Date(timeIntervalSince1970: 1_700_000_000),
            durationMs: 640,
            scheduledDays: 3.25,
            reviewState: "hard",
            deviceId: "device-a",
            sourceReviewLogId: nil
        )
        let record = CloudRecordCodec.record(from: event)
        XCTAssertNil(record.fields["payload"], "fields, not one JSON blob")
        XCTAssertEqual(
            record.fields["schemaVersion"]?.intValue, CloudSchema.schemaVersion
        )
        XCTAssertNotNil(record.fields["updatedAt"]?.dateValue)
        XCTAssertEqual(CloudRecordCodec.reviewEvent(from: record), event)
    }

    // MARK: Incremental push

    func testOnlyChangedEntitiesAreSent() async throws {
        let harness = try makeDevice()
        try await submitReview(harness, eventID: "evt-1", lemma: "resilient", grade: 3)

        _ = await harness.engine.performSync(using: harness.database)

        let saved = harness.database.modifyCalls.flatMap(\.saved)
        XCTAssertTrue(saved.contains("evt-1"))
        XCTAssertEqual(
            saved.filter { $0.hasPrefix("ws_") }.count, 1,
            "only the touched word state is sent"
        )
        XCTAssertTrue(
            saved.allSatisfy { !$0.hasPrefix("ledger_") },
            "unchanged entities never upload"
        )
    }

    func testSecondSyncWithNoChangesSendsZeroRecords() async throws {
        let harness = try makeDevice()
        try await submitReview(harness, eventID: "evt-1", lemma: "resilient", grade: 3)

        _ = await harness.engine.performSync(using: harness.database)
        let callsAfterFirst = harness.database.modifyCalls.count

        let summary = await harness.engine.performSync(using: harness.database)
        XCTAssertTrue(summary.success)
        XCTAssertEqual(summary.sentRecords, 0)
        XCTAssertEqual(summary.fetchedRecords, 0)
        XCTAssertEqual(
            harness.database.modifyCalls.count, callsAfterFirst,
            "a no-change sync issues no modify call"
        )
    }

    func testLocalEditsWithoutAReviewUpload() async throws {
        // Models mark the shared store, so this engine reads that one.
        let container = try makeInMemoryContainer()
        let engine = CloudSyncEngine(modelContainer: container, stateStore: .shared)
        let database = FakeCloudDatabase()
        let context = ModelContext(container)
        let profile = UserProfile.resolveActiveProfile(modelContext: context)
        let state = UserWordState(userId: profile.userId, lemma: "ephemeral", status: .learning)
        context.insert(state)
        try context.save()
        _ = await engine.performSync(using: database)
        let callsBeforeEdit = database.modifyCalls.count

        state.status = .ignored
        profile.markIgnored("ephemeral")
        try context.save()
        _ = await engine.performSync(using: database)

        XCTAssertGreaterThan(database.modifyCalls.count, callsBeforeEdit, "the edit alone triggers an upload")
        let stateName = CloudRecordCodec.wordStateRecordName(userId: profile.userId, lemma: "ephemeral")
        let uploadedState = database.records[stateName].flatMap(CloudRecordCodec.wordState(from:))
        XCTAssertEqual(uploadedState?.statusRawValue, UserWordStatus.ignored.rawValue)
        let profileName = CloudRecordCodec.profileRecordName(userId: profile.userId)
        let uploadedProfile = database.records[profileName].flatMap(CloudRecordCodec.profile(from:))
        XCTAssertEqual(uploadedProfile?.ignoredWords, ["ephemeral"])
    }

    func testDeletesBecomeRecordDeletionsAndTombstones() async throws {
        let harness = try makeDevice()
        try await submitReview(harness, eventID: "evt-1", lemma: "resilient", grade: 3)
        _ = await harness.engine.performSync(using: harness.database)

        let key = UserWordState.makeKey(userId: userId, lemma: "resilient")
        harness.stateStore.markWordStateDeleted(key: key)
        _ = await harness.engine.performSync(using: harness.database)

        let expectedName = CloudRecordCodec.wordStateRecordName(
            userId: userId, lemma: "resilient"
        )
        XCTAssertTrue(
            harness.database.modifyCalls.flatMap(\.deleted).contains(expectedName)
        )
        XCTAssertNil(harness.database.records[expectedName])
        XCTAssertTrue(
            harness.stateStore.snapshot.tombstonedWordStateKeys.contains(key),
            "tombstone persists so the state can never resurrect"
        )
    }

    // MARK: Two-device merges

    func testTwoDevicesEditingDifferentLemmasMergeBoth() async throws {
        let database = FakeCloudDatabase()
        let deviceA = try makeDevice(database: database)
        let deviceB = try makeDevice(database: database)

        try await submitReview(deviceA, eventID: "evt-a", lemma: "resilient", grade: 3)
        try await submitReview(deviceB, eventID: "evt-b", lemma: "spectator", grade: 4)

        _ = await deviceA.engine.performSync(using: database)
        _ = await deviceB.engine.performSync(using: database)
        _ = await deviceA.engine.performSync(using: database)

        for device in [deviceA, deviceB] {
            let context = ModelContext(device.container)
            let events = try context.fetch(FetchDescriptor<ReviewEvent>())
            XCTAssertEqual(
                Set(events.map(\.eventId)), ["evt-a", "evt-b"],
                "both devices converge on both events"
            )
            let states = try context.fetch(FetchDescriptor<UserWordState>())
            XCTAssertEqual(
                Set(states.map(\.lemma)), ["resilient", "spectator"]
            )
        }
    }

    func testSameLemmaConcurrentGradesMergeByEventIdAndReplayOnce() async throws {
        let database = FakeCloudDatabase()
        let deviceA = try makeDevice(database: database)
        let deviceB = try makeDevice(database: database)
        let base = Date(timeIntervalSince1970: 1_700_000_000)

        try await submitReview(
            deviceA, eventID: "evt-a", lemma: "resilient", grade: 3, now: base
        )
        try await submitReview(
            deviceB, eventID: "evt-b", lemma: "resilient", grade: 2,
            now: base.addingTimeInterval(600)
        )

        _ = await deviceA.engine.performSync(using: database)
        _ = await deviceB.engine.performSync(using: database)
        _ = await deviceA.engine.performSync(using: database)
        // A second pass on both devices must not change anything further.
        _ = await deviceB.engine.performSync(using: database)
        _ = await deviceA.engine.performSync(using: database)

        var stabilities: [Double] = []
        for device in [deviceA, deviceB] {
            let context = ModelContext(device.container)
            let events = try context.fetch(FetchDescriptor<ReviewEvent>())
            XCTAssertEqual(
                events.count, 2, "each event appears exactly once"
            )
            let key = UserWordState.makeKey(userId: userId, lemma: "resilient")
            let state = try XCTUnwrap(
                context.fetch(
                    FetchDescriptor<UserWordState>(
                        predicate: #Predicate { $0.userLemmaKey == key }
                    )
                ).first
            )
            XCTAssertEqual(state.reviewCount, 2)
            stabilities.append(state.stability)
        }
        XCTAssertEqual(
            stabilities[0], stabilities[1], accuracy: 1e-9,
            "replay converges to identical state on both devices"
        )
    }

    // MARK: Relaunch persistence

    func testSyncStateSurvivesRelaunch() async throws {
        let database = FakeCloudDatabase()
        let stateFile = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(UUID().uuidString).json")
        let container = try makeInMemoryContainer()

        let firstStore = CloudSyncStateStore(fileURL: stateFile)
        let firstEngine = CloudSyncEngine(
            modelContainer: container, stateStore: firstStore
        )
        let coordinator = ReviewWriteCoordinator(modelContainer: container)
        _ = try await coordinator.recordExplicitReview(
            eventID: "evt-1", grade: 3, lemma: "resilient", durationMs: 0
        )
        firstStore.markReviewEventDirty(
            id: "evt-1",
            wordStateKey: UserWordState.makeKey(userId: userId, lemma: "resilient")
        )
        _ = await firstEngine.performSync(using: database)
        let tokenAfterFirst = firstStore.snapshot.changeToken
        XCTAssertNotNil(tokenAfterFirst)

        // Relaunch: fresh store instance from the same file, fresh engine.
        let secondStore = CloudSyncStateStore(fileURL: stateFile)
        XCTAssertEqual(secondStore.snapshot.changeToken, tokenAfterFirst)
        let secondEngine = CloudSyncEngine(
            modelContainer: container, stateStore: secondStore
        )
        let summary = await secondEngine.performSync(using: database)
        XCTAssertTrue(summary.success)
        XCTAssertEqual(
            summary.fetchedRecords, 0,
            "persisted token prevents refetching already-seen changes"
        )
    }

    // MARK: v1 migration

    func testV1SnapshotImportsOnceAndMarkerBlocksRepeatImport() async throws {
        let database = FakeCloudDatabase()
        try await database.ensureZone()
        let harness = try makeDevice(database: database)

        let v1Events = [
            SyncReviewEvent(
                eventId: "v1-evt-1",
                userId: userId,
                lemma: "ember",
                grade: 3,
                reviewDate: Date(timeIntervalSince1970: 1_690_000_000),
                durationMs: 300,
                scheduledDays: 1.4,
                reviewState: "good",
                deviceId: "legacy",
                sourceReviewLogId: nil
            )
        ]
        database.seedRecord(makeV1Record(events: v1Events))

        _ = await harness.engine.performSync(using: harness.database)

        let context = ModelContext(harness.container)
        let imported = try context.fetch(FetchDescriptor<ReviewEvent>())
        XCTAssertEqual(imported.map(\.eventId), ["v1-evt-1"])
        let markerName = CloudRecordCodec.migrationMarkerRecordName(
            userId: userId
        )
        XCTAssertNotNil(
            harness.database.records[markerName],
            "migration marker is created after the initial import"
        )

        // A later sync with an unchanged v1 snapshot imports nothing new.
        _ = await harness.engine.performSync(using: harness.database)
        XCTAssertEqual(
            try context.fetch(FetchDescriptor<ReviewEvent>()).count, 1
        )
    }

    func testOlderV1WritersKeepMergingUnseenEventsWithoutResurrectingTombstones() async throws {
        let database = FakeCloudDatabase()
        try await database.ensureZone()
        let harness = try makeDevice(database: database)

        database.seedRecord(makeV1Record(events: []))
        _ = await harness.engine.performSync(using: harness.database)

        // Tombstone a state, then an old client writes a v1 snapshot that
        // still contains it plus one unseen event.
        let tombstonedKey = UserWordState.makeKey(userId: userId, lemma: "ghost")
        harness.stateStore.markWordStateDeleted(key: tombstonedKey)

        let legacyState = SyncUserWordState(
            userLemmaKey: tombstonedKey,
            userId: userId,
            lemma: "ghost",
            statusRawValue: UserWordStatus.learning.rawValue,
            stability: 4,
            difficulty: 5,
            retrievability: 0.8,
            nextReviewDate: nil,
            lastReviewDate: nil,
            reviewCount: 1,
            lapseCount: 0,
            stateUpdatedAt: Date(timeIntervalSince1970: 1_695_000_000),
            createdAt: Date(timeIntervalSince1970: 1_690_000_000)
        )
        let newEvent = SyncReviewEvent(
            eventId: "v1-late-1",
            userId: userId,
            lemma: "resilient",
            grade: 3,
            reviewDate: Date(timeIntervalSince1970: 1_695_100_000),
            durationMs: 250,
            scheduledDays: 2.0,
            reviewState: "good",
            deviceId: "legacy",
            sourceReviewLogId: nil
        )
        database.seedRecord(
            makeV1Record(events: [newEvent], states: [legacyState])
        )

        _ = await harness.engine.performSync(using: harness.database)

        let context = ModelContext(harness.container)
        let events = try context.fetch(FetchDescriptor<ReviewEvent>())
        XCTAssertTrue(events.contains { $0.eventId == "v1-late-1" })
        let ghosts = try context.fetch(FetchDescriptor<UserWordState>())
            .filter { $0.lemma == "ghost" }
        XCTAssertTrue(
            ghosts.isEmpty,
            "a v2 tombstone must never be resurrected by v1 data"
        )
    }

    // MARK: Large datasets

    func testDatasetLargerThanOneRecordFieldSyncsAsIndividualRecords() async throws {
        let harness = try makeDevice()
        let coordinator = ReviewWriteCoordinator(
            modelContainer: harness.container
        )
        let base = Date(timeIntervalSince1970: 1_700_000_000)

        for index in 0..<100 {
            let eventID = "bulk-\(index)"
            _ = try await coordinator.recordExplicitReview(
                eventID: eventID,
                grade: (index % 4) + 1,
                lemma: "word\(index % 40)",
                durationMs: 100,
                now: base.addingTimeInterval(Double(index) * 3600)
            )
            harness.stateStore.markReviewEventDirty(
                id: eventID,
                wordStateKey: UserWordState.makeKey(
                    userId: userId, lemma: "word\(index % 40)"
                )
            )
        }

        let summary = await harness.engine.performSync(using: harness.database)
        XCTAssertTrue(summary.success)
        XCTAssertEqual(
            harness.database.records.keys.filter { $0.hasPrefix("bulk-") }.count,
            100,
            "every event is its own record; no single-field payload limit applies"
        )
    }

    // MARK: Zone loss

    func testZoneLossRecreatesZoneAndReenqueuesEverything() async throws {
        let harness = try makeDevice()
        try await submitReview(harness, eventID: "evt-1", lemma: "resilient", grade: 3)
        _ = await harness.engine.performSync(using: harness.database)

        harness.database.deleteZone()

        let summary = await harness.engine.performSync(using: harness.database)
        XCTAssertTrue(summary.success)
        XCTAssertNotNil(
            harness.database.records["evt-1"],
            "all local entities re-upload after zone recreation"
        )
    }

    // MARK: - Harness

    private struct DeviceHarness {
        let container: ModelContainer
        let stateStore: CloudSyncStateStore
        let engine: CloudSyncEngine
        let database: FakeCloudDatabase
    }

    private func makeDevice(
        database: FakeCloudDatabase = FakeCloudDatabase()
    ) throws -> DeviceHarness {
        let container = try makeInMemoryContainer()
        let stateStore = CloudSyncStateStore(fileURL: nil)
        let engine = CloudSyncEngine(
            modelContainer: container,
            stateStore: stateStore
        )
        return DeviceHarness(
            container: container,
            stateStore: stateStore,
            engine: engine,
            database: database
        )
    }

    private func submitReview(
        _ harness: DeviceHarness,
        eventID: String,
        lemma: String,
        grade: Int,
        now: Date = Date(timeIntervalSince1970: 1_700_000_000)
    ) async throws {
        let coordinator = ReviewWriteCoordinator(
            modelContainer: harness.container
        )
        _ = try await coordinator.recordExplicitReview(
            eventID: eventID,
            grade: grade,
            lemma: lemma,
            durationMs: 0,
            now: now
        )
        harness.stateStore.markReviewEventDirty(
            id: eventID,
            wordStateKey: UserWordState.makeKey(userId: userId, lemma: lemma)
        )
    }

    private func makeV1Record(
        events: [SyncReviewEvent],
        states: [SyncUserWordState] = []
    ) -> CloudRecord {
        let snapshot = SyncSnapshot(
            reviewEvents: events,
            userWordStates: states,
            userProfiles: [],
            generatedAt: Date(timeIntervalSince1970: 1_695_000_000)
        )
        let payload = (try? JSONEncoder().encode(snapshot)) ?? Data()
        let encoded = Data(userId.utf8).base64EncodedString()
            .replacingOccurrences(of: "=", with: "")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
        return CloudRecord(
            recordName: "sync_\(encoded)",
            recordType: CloudSchema.v1SnapshotType,
            fields: ["payload": .data(payload)]
        )
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(LexicalSchemaV6.models)
        let configuration = ModelConfiguration(
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
