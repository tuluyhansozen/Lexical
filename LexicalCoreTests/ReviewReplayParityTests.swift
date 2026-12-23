import Foundation
import LexicalCore
import SwiftData
import XCTest

/// Local review writes and CloudKit replay must produce identical state for
/// every grade sequence, including grade 2 (Hard), which historically chose a
/// different formula on each path.
final class ReviewReplayParityTests: XCTestCase {
    private let userId = UserProfile.fallbackLocalUserID

    func testReplayMatchesLocalWritesForSequenceWithEveryGrade() async throws {
        try await assertParity(for: [3, 2, 1, 4, 2, 3], lemma: "resilient")
    }

    func testReplayMatchesLocalWritesForHardOnlySequence() async throws {
        try await assertParity(for: [2, 2, 2], lemma: "spectator")
    }

    func testReplayMatchesLocalWritesForLapseHeavySequence() async throws {
        try await assertParity(for: [1, 1, 3, 1, 4], lemma: "luminous")
    }

    func testReplayIgnoresSessionAndImplicitEvents() async throws {
        let container = try makeInMemoryContainer()
        let coordinator = ReviewWriteCoordinator(modelContainer: container)
        let base = Date(timeIntervalSince1970: 1_700_000_000)

        _ = try await coordinator.recordExplicitReview(
            eventID: "explicit-1",
            grade: 3,
            lemma: "ember",
            durationMs: 500,
            now: base
        )
        try await coordinator.recordSessionAttempt(
            eventID: "session-1",
            grade: 2,
            lemma: "ember",
            durationMs: 200,
            scheduledDays: 0.5,
            now: base.addingTimeInterval(3600)
        )
        _ = try await coordinator.recordExplicitReview(
            eventID: "explicit-2",
            grade: 2,
            lemma: "ember",
            durationMs: 700,
            now: base.addingTimeInterval(2 * 86_400)
        )

        let (localState, events) = try fetchState(
            lemma: "ember", container: container
        )
        XCTAssertEqual(events.count, 3, "session event is persisted")

        let replayed = try await replay(events: events, lemma: "ember")
        assertStatesMatch(replayed: replayed, local: localState)
        XCTAssertEqual(
            replayed.reviewCount, 2,
            "only explicit events replay FSRS transitions"
        )
    }

    private func assertParity(
        for grades: [Int],
        lemma: String
    ) async throws {
        let container = try makeInMemoryContainer()
        let coordinator = ReviewWriteCoordinator(modelContainer: container)
        let base = Date(timeIntervalSince1970: 1_700_000_000)

        for (index, grade) in grades.enumerated() {
            _ = try await coordinator.recordExplicitReview(
                eventID: "evt-\(lemma)-\(index)",
                grade: grade,
                lemma: lemma,
                durationMs: 400,
                now: base.addingTimeInterval(Double(index) * 3.7 * 86_400)
            )
        }

        let (localState, events) = try fetchState(
            lemma: lemma, container: container
        )
        XCTAssertEqual(events.count, grades.count)

        let replayed = try await replay(events: events, lemma: lemma)
        assertStatesMatch(replayed: replayed, local: localState)
    }

    private func assertStatesMatch(
        replayed: SyncUserWordState,
        local: UserWordState,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        XCTAssertEqual(
            replayed.stability, local.stability,
            accuracy: 1e-9, file: file, line: line
        )
        XCTAssertEqual(
            replayed.difficulty, local.difficulty,
            accuracy: 1e-9, file: file, line: line
        )
        let replayedNext = replayed.nextReviewDate?.timeIntervalSince1970 ?? -1
        let localNext = local.nextReviewDate?.timeIntervalSince1970 ?? -2
        XCTAssertLessThan(
            abs(replayedNext - localNext), 1e-6,
            "nextReviewDate must match", file: file, line: line
        )
        XCTAssertEqual(
            replayed.lapseCount, local.lapseCount, file: file, line: line
        )
        XCTAssertEqual(
            replayed.statusRawValue, local.statusRawValue,
            file: file, line: line
        )
    }

    private func replay(
        events: [ReviewEvent],
        lemma: String
    ) async throws -> SyncUserWordState {
        let syncEvents = events.map { event in
            SyncReviewEvent(
                eventId: event.eventId,
                userId: event.userId,
                lemma: event.lemma,
                grade: event.grade,
                reviewDate: event.reviewDate,
                durationMs: event.durationMs,
                scheduledDays: event.scheduledDays,
                reviewState: event.reviewState,
                deviceId: event.deviceId,
                sourceReviewLogId: event.sourceReviewLogId
            )
        }
        let local = SyncSnapshot(
            reviewEvents: syncEvents,
            userWordStates: [],
            userProfiles: [],
            generatedAt: Date(timeIntervalSince1970: 1_700_100_000)
        )
        let empty = SyncSnapshot(
            reviewEvents: [],
            userWordStates: [],
            userProfiles: [],
            generatedAt: Date(timeIntervalSince1970: 1_700_100_000)
        )
        let resolver = SyncConflictResolver()
        let merged = await resolver.merge(local: local, remote: empty)
        let key = UserWordState.makeKey(userId: userId, lemma: lemma)
        return try XCTUnwrap(
            merged.snapshot.userWordStates.first { $0.userLemmaKey == key },
            "replayed state must exist for \(key)"
        )
    }

    private func fetchState(
        lemma: String,
        container: ModelContainer
    ) throws -> (UserWordState, [ReviewEvent]) {
        let context = ModelContext(container)
        let key = UserWordState.makeKey(userId: userId, lemma: lemma)
        let state = try XCTUnwrap(
            try context.fetch(
                FetchDescriptor<UserWordState>(
                    predicate: #Predicate { $0.userLemmaKey == key }
                )
            ).first
        )
        let normalizedLemma = lemma.lowercased()
        let events = try context.fetch(
            FetchDescriptor<ReviewEvent>(
                predicate: #Predicate { $0.lemma == normalizedLemma }
            )
        ).sorted { $0.reviewDate < $1.reviewDate }
        return (state, events)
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
