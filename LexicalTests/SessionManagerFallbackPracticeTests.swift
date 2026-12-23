import XCTest
import SwiftData
import LexicalCore
@testable import Lexical

@MainActor
final class SessionManagerFallbackPracticeTests: XCTestCase {
    func testNoDueShowsFallbackAction() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let userId = UserProfile.resolveActiveProfile(modelContext: context).userId
        let now = Date()

        try setPremium(modelContext: context)

        seedLexeme("future", modelContext: context)
        seedState(
            userId: userId,
            lemma: "future",
            status: .learning,
            nextReviewDate: now.addingTimeInterval(60 * 60),
            stability: 4.0,
            reviewCount: 2,
            modelContext: context
        )
        try context.save()

        let manager = SessionManager(modelContext: context)
        manager.startSession()

        XCTAssertTrue(manager.isSessionComplete)
        XCTAssertTrue(manager.canStartFallbackPractice)
        XCTAssertEqual(manager.sessionMode, .dueOnly)
        XCTAssertTrue(manager.queue.isEmpty)
    }

    func testNoDueFreeUserCannotStartFallbackPractice() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let userId = UserProfile.resolveActiveProfile(modelContext: context).userId
        let now = Date()

        seedLexeme("futurefree", modelContext: context)
        seedState(
            userId: userId,
            lemma: "futurefree",
            status: .learning,
            nextReviewDate: now.addingTimeInterval(60 * 60),
            stability: 4.0,
            reviewCount: 2,
            modelContext: context
        )
        try context.save()

        let manager = SessionManager(modelContext: context)
        manager.startSession()

        XCTAssertFalse(manager.isPremiumUser)
        XCTAssertFalse(manager.canStartFallbackPractice)
        XCTAssertTrue(manager.isSessionComplete)
    }

    func testFallbackSelectsLearningNewNonDueFirst() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let userId = UserProfile.resolveActiveProfile(modelContext: context).userId
        let now = Date()

        try setPremium(modelContext: context)

        seedLexeme("alpha", modelContext: context)
        seedLexeme("beta", modelContext: context)
        seedLexeme("charlie", modelContext: context)
        seedLexeme("knownword", modelContext: context)
        seedLexeme("ignoredword", modelContext: context)

        seedState(
            userId: userId,
            lemma: "alpha",
            status: .learning,
            nextReviewDate: now.addingTimeInterval(60 * 60),
            stability: 5.0,
            reviewCount: 2,
            modelContext: context
        )
        seedState(
            userId: userId,
            lemma: "beta",
            status: .new,
            nextReviewDate: now.addingTimeInterval(60 * 60),
            stability: 2.0,
            reviewCount: 0,
            modelContext: context
        )
        seedState(
            userId: userId,
            lemma: "charlie",
            status: .learning,
            nextReviewDate: now.addingTimeInterval(30 * 60),
            stability: 9.0,
            reviewCount: 1,
            modelContext: context
        )
        seedState(
            userId: userId,
            lemma: "knownword",
            status: .known,
            nextReviewDate: now.addingTimeInterval(10 * 60),
            stability: 1.0,
            reviewCount: 10,
            modelContext: context
        )
        seedState(
            userId: userId,
            lemma: "ignoredword",
            status: .ignored,
            nextReviewDate: now.addingTimeInterval(5 * 60),
            stability: 1.0,
            reviewCount: 3,
            modelContext: context
        )
        try context.save()

        let manager = SessionManager(modelContext: context)
        manager.startFallbackPracticeSession()

        XCTAssertEqual(manager.sessionMode, .fallbackPractice)
        XCTAssertEqual(manager.queue.map(\.lemma), ["charlie", "beta", "alpha"])
    }

    func testFallbackUsesKnownBackupWhenNoLearningNew() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let userId = UserProfile.resolveActiveProfile(modelContext: context).userId
        let now = Date()

        try setPremium(modelContext: context)

        seedLexeme("k1", modelContext: context)
        seedLexeme("k2", modelContext: context)

        seedState(
            userId: userId,
            lemma: "k1",
            status: .known,
            nextReviewDate: now.addingTimeInterval(2 * 60 * 60),
            stability: 70.0,
            reviewCount: 8,
            modelContext: context
        )
        seedState(
            userId: userId,
            lemma: "k2",
            status: .known,
            nextReviewDate: now.addingTimeInterval(60 * 60),
            stability: 50.0,
            reviewCount: 6,
            modelContext: context
        )
        try context.save()

        let manager = SessionManager(modelContext: context)
        manager.startFallbackPracticeSession()

        XCTAssertEqual(manager.queue.map(\.lemma), ["k2", "k1"])
        XCTAssertTrue(manager.queue.allSatisfy { $0.status == .known })
    }

    func testFallbackQueueSortedSoonestThenLowerStability() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let userId = UserProfile.resolveActiveProfile(modelContext: context).userId
        let now = Date()

        try setPremium(modelContext: context)

        seedLexeme("delta", modelContext: context)
        seedLexeme("echo", modelContext: context)
        seedLexeme("foxtrot", modelContext: context)

        seedState(
            userId: userId,
            lemma: "delta",
            status: .learning,
            nextReviewDate: now.addingTimeInterval(2 * 60 * 60),
            stability: 1.0,
            reviewCount: 1,
            modelContext: context
        )
        seedState(
            userId: userId,
            lemma: "echo",
            status: .new,
            nextReviewDate: now.addingTimeInterval(60 * 60),
            stability: 8.0,
            reviewCount: 0,
            modelContext: context
        )
        seedState(
            userId: userId,
            lemma: "foxtrot",
            status: .learning,
            nextReviewDate: now.addingTimeInterval(2 * 60 * 60),
            stability: 0.5,
            reviewCount: 3,
            modelContext: context
        )
        try context.save()

        let manager = SessionManager(modelContext: context)
        manager.startFallbackPracticeSession()

        XCTAssertEqual(manager.queue.map(\.lemma), ["echo", "foxtrot", "delta"])
    }

    func testFallbackQueueLimitedToTen() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let userId = UserProfile.resolveActiveProfile(modelContext: context).userId
        let now = Date()

        try setPremium(modelContext: context)

        for index in 0..<12 {
            let lemma = "lemma\(index)"
            seedLexeme(lemma, modelContext: context)
            seedState(
                userId: userId,
                lemma: lemma,
                status: .learning,
                nextReviewDate: now.addingTimeInterval(TimeInterval((index + 1) * 60)),
                stability: Double(index),
                reviewCount: 1,
                modelContext: context
            )
        }
        try context.save()

        let manager = SessionManager(modelContext: context)
        manager.startFallbackPracticeSession()

        XCTAssertEqual(manager.queue.count, 10)
    }

    func testFallbackAgainHardLoggedGoodEasyNotLogged() async throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let userId = UserProfile.resolveActiveProfile(modelContext: context).userId
        let now = Date()

        try setPremium(modelContext: context)

        // One card per grade: a deferred card never repeats immediately, so the
        // four grades land on four different cards.
        for (offset, lemma) in ["practice1", "practice2", "practice3", "practice4"].enumerated() {
            seedLexeme(lemma, modelContext: context)
            seedState(
                userId: userId,
                lemma: lemma,
                status: .learning,
                nextReviewDate: now.addingTimeInterval(Double(60 * 60 + offset * 60)),
                stability: 6.0,
                reviewCount: 2,
                modelContext: context
            )
        }
        try context.save()

        let manager = SessionManager(modelContext: context)
        manager.startFallbackPracticeSession()
        XCTAssertEqual(manager.queue.map(\.lemma), ["practice1", "practice2", "practice3", "practice4"])

        for grade in [1, 2, 3, 4] {
            manager.submitGrade(grade)
            await XCTAssertEventually(manager)
        }

        XCTAssertEqual(
            try fetchEvents(lemma: "practice1", modelContext: context).map(\.reviewState),
            [ReviewEvent.sessionReviewState(for: 1)]
        )
        XCTAssertEqual(
            try fetchEvents(lemma: "practice2", modelContext: context).map(\.reviewState),
            [ReviewEvent.sessionReviewState(for: 2)]
        )
        XCTAssertTrue(try fetchEvents(lemma: "practice3", modelContext: context).isEmpty, "fallback Good is not logged")
        XCTAssertTrue(try fetchEvents(lemma: "practice4", modelContext: context).isEmpty, "fallback Easy is not logged")
    }

    func testFallbackDoesNotMutateUserWordStateSchedule() async throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let userId = UserProfile.resolveActiveProfile(modelContext: context).userId
        let now = Date()
        let nextReviewDate = now.addingTimeInterval(90 * 60)

        try setPremium(modelContext: context)

        seedLexeme("stable", modelContext: context)
        seedState(
            userId: userId,
            lemma: "stable",
            status: .learning,
            nextReviewDate: nextReviewDate,
            stability: 8.0,
            reviewCount: 3,
            modelContext: context
        )
        try context.save()

        let before = try XCTUnwrap(fetchState(userId: userId, lemma: "stable", modelContext: context))

        let manager = SessionManager(modelContext: context)
        manager.startFallbackPracticeSession()

        manager.submitGrade(1)
        let firstFinished = await waitUntil { !manager.isSubmittingGrade }
        XCTAssertTrue(firstFinished)
        manager.submitGrade(2)
        let secondFinished = await waitUntil { !manager.isSubmittingGrade }
        XCTAssertTrue(secondFinished)
        manager.submitGrade(3)
        let thirdFinished = await waitUntil { !manager.isSubmittingGrade }
        XCTAssertTrue(thirdFinished)
        manager.submitGrade(4)
        let fourthFinished = await waitUntil { !manager.isSubmittingGrade }
        XCTAssertTrue(fourthFinished)

        let after = try XCTUnwrap(fetchState(userId: userId, lemma: "stable", modelContext: context))
        XCTAssertEqual(after.reviewCount, before.reviewCount)
        XCTAssertEqual(after.stability, before.stability, accuracy: 0.0001)
        XCTAssertEqual(after.difficulty, before.difficulty, accuracy: 0.0001)
        XCTAssertEqual(after.nextReviewDate, before.nextReviewDate)
        XCTAssertEqual(after.lastReviewDate, before.lastReviewDate)
    }

    func testDueModeStillPerformsExplicitUpdates() async throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let userId = UserProfile.resolveActiveProfile(modelContext: context).userId
        let now = Date()

        seedLexeme("dueword", modelContext: context)
        seedState(
            userId: userId,
            lemma: "dueword",
            status: .learning,
            nextReviewDate: now.addingTimeInterval(-60),
            stability: 5.0,
            reviewCount: 2,
            modelContext: context
        )
        try context.save()

        let before = try XCTUnwrap(fetchState(userId: userId, lemma: "dueword", modelContext: context))
        let beforeReviewCount = before.reviewCount
        let manager = SessionManager(modelContext: context)
        manager.startSession(mode: .dueOnly)
        XCTAssertEqual(manager.queue.count, 1)

        manager.submitGrade(4)
        let finished = await waitUntil { !manager.isSubmittingGrade && manager.queue.isEmpty }
        XCTAssertTrue(finished)

        let after = try XCTUnwrap(fetchState(userId: userId, lemma: "dueword", modelContext: context))
        XCTAssertEqual(after.reviewCount, beforeReviewCount + 1)
        XCTAssertNotNil(after.lastReviewDate)
        XCTAssertTrue((after.nextReviewDate ?? .distantPast) > now)

        let events = try fetchEvents(lemma: "dueword", modelContext: context)
        XCTAssertEqual(events.last?.reviewState, ReviewEvent.reviewState(for: 4))
    }

    func testRemoveCurrentCardFromDeckRemovesImmediatelyAndIgnoresWord() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let userId = UserProfile.resolveActiveProfile(modelContext: context).userId
        let now = Date()

        seedLexeme("keepword", modelContext: context)
        seedLexeme("dropword", modelContext: context)
        for lemma in ["keepword", "dropword"] {
            seedState(
                userId: userId,
                lemma: lemma,
                status: .learning,
                nextReviewDate: now.addingTimeInterval(-60),
                stability: 2.0,
                reviewCount: 1,
                modelContext: context
            )
        }
        try context.save()

        let manager = SessionManager(modelContext: context)
        manager.startSession(mode: .dueOnly)
        XCTAssertEqual(manager.queue.count, 2)

        let removedLemma = try XCTUnwrap(manager.currentCard?.lemma)
        manager.removeCurrentCardFromDeck()

        // Removal must apply synchronously so the next card is current right away.
        XCTAssertEqual(manager.queue.count, 1)
        XCTAssertFalse(manager.isSessionComplete)
        XCTAssertNotEqual(manager.currentCard?.lemma, removedLemma)

        let removedState = try XCTUnwrap(fetchState(userId: userId, lemma: removedLemma, modelContext: context))
        XCTAssertEqual(removedState.status, .ignored)

        manager.removeCurrentCardFromDeck()
        XCTAssertTrue(manager.queue.isEmpty)
        XCTAssertTrue(manager.isSessionComplete)
    }

    // MARK: - Deferred reinforcement (device-local, never persisted)

    func testFirstGoodDefersReinforcementWithoutTouchingTheFSRSDueDate() async throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let userId = UserProfile.resolveActiveProfile(modelContext: context).userId
        let base = Date(timeIntervalSince1970: 1_720_000_000)
        for (offset, lemma) in ["alpha", "beta", "gamma"].enumerated() {
            seedLexeme(lemma, modelContext: context)
            seedState(userId: userId, lemma: lemma, status: .learning,
                      nextReviewDate: base.addingTimeInterval(Double(-60 + offset * 10)),
                      stability: 3.0, reviewCount: 1, modelContext: context)
        }
        try context.save()
        let originalDue = try XCTUnwrap(fetchState(userId: userId, lemma: "alpha", modelContext: context)?.nextReviewDate)

        var clock = base
        let manager = SessionManager(modelContext: context, now: { clock })
        manager.startSession(mode: .dueOnly)
        XCTAssertEqual(manager.currentCard?.lemma, "alpha")

        manager.submitGrade(3)
        await XCTAssertEventually(manager)

        XCTAssertEqual(manager.currentCard?.lemma, "beta", "alpha moved behind other cards")
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(manager.sessionNotBefore(for: "alpha")), base.addingTimeInterval(60))
        XCTAssertEqual(manager.completedCount, 0)
        XCTAssertEqual(manager.reinforcementRemainingCount, 1)
        XCTAssertEqual(fetchState(userId: userId, lemma: "alpha", modelContext: context)?.nextReviewDate, originalDue,
                       "sessionNotBefore never reaches UserWordState")

        // Replaying the persisted events (the CloudKit path) must not schedule
        // anything either: the deferral exists only in the session queue.
        let events = try fetchEvents(lemma: "alpha", modelContext: context)
        XCTAssertEqual(events.map(\.reviewState), [ReviewEvent.sessionReviewState(for: 3)])
        let local = SyncSnapshot(reviewEvents: events.map(syncEvent), userWordStates: [], userProfiles: [], generatedAt: base)
        let empty = SyncSnapshot(reviewEvents: [], userWordStates: [], userProfiles: [], generatedAt: base)
        let merged = await SyncConflictResolver().merge(local: local, remote: empty)
        let key = UserWordState.makeKey(userId: userId, lemma: "alpha")
        XCTAssertNil(
            merged.snapshot.userWordStates.first { $0.userLemmaKey == key }?.nextReviewDate,
            "a session attempt never becomes an FSRS due date on replay"
        )

        clock = base.addingTimeInterval(61)
        manager.submitGrade(4)
        await XCTAssertEventually(manager)
        manager.submitGrade(4)
        await XCTAssertEventually(manager)
        XCTAssertEqual(manager.currentCard?.lemma, "alpha", "eligible again once the delay passed and other cards ran")
        XCTAssertFalse(manager.isSessionComplete)
    }

    func testSoleDeferredCardFinishesTheSessionInsteadOfRepeating() async throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let userId = UserProfile.resolveActiveProfile(modelContext: context).userId
        let base = Date(timeIntervalSince1970: 1_720_000_000)
        seedLexeme("solo", modelContext: context)
        seedState(userId: userId, lemma: "solo", status: .learning, nextReviewDate: base.addingTimeInterval(-60),
                  stability: 3.0, reviewCount: 1, modelContext: context)
        try context.save()
        let originalDue = fetchState(userId: userId, lemma: "solo", modelContext: context)?.nextReviewDate

        let manager = SessionManager(modelContext: context, now: { base })
        manager.startSession(mode: .dueOnly)
        manager.submitGrade(3)
        await XCTAssertEventually(manager)

        XCTAssertTrue(manager.isSessionComplete, "the only card must not reappear immediately")
        XCTAssertNil(manager.currentCard)
        XCTAssertEqual(fetchState(userId: userId, lemma: "solo", modelContext: context)?.nextReviewDate, originalDue)
        XCTAssertEqual(fetchState(userId: userId, lemma: "solo", modelContext: context)?.status, .learning)
    }

    func testDeferredCardStaysBlockedUntilItsDelayPasses() async throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let userId = UserProfile.resolveActiveProfile(modelContext: context).userId
        let base = Date(timeIntervalSince1970: 1_720_000_000)
        for (offset, lemma) in ["alpha", "beta"].enumerated() {
            seedLexeme(lemma, modelContext: context)
            seedState(userId: userId, lemma: lemma, status: .learning,
                      nextReviewDate: base.addingTimeInterval(Double(-60 + offset * 10)),
                      stability: 3.0, reviewCount: 1, modelContext: context)
        }
        try context.save()

        let manager = SessionManager(modelContext: context, now: { base })
        manager.startSession(mode: .dueOnly)
        manager.submitGrade(1)
        await XCTAssertEventually(manager)
        XCTAssertEqual(manager.currentCard?.lemma, "beta")
        manager.submitGrade(4)
        await XCTAssertEventually(manager)

        XCTAssertTrue(manager.isSessionComplete, "alpha is still inside its 60 s window, so nothing is eligible")
        XCTAssertEqual(manager.completedCount, 1, "progress counts unique scheduled cards that graduated")
    }

    // MARK: - Safe removal

    func testRemovalCanBeUndoneRestoringStateAndDueDate() throws {
        let container = try makeInMemoryContainer()
        let context = container.mainContext
        let userId = UserProfile.resolveActiveProfile(modelContext: context).userId
        let base = Date(timeIntervalSince1970: 1_720_000_000)
        seedLexeme("undoword", modelContext: context)
        seedLexeme("other", modelContext: context)
        seedState(userId: userId, lemma: "undoword", status: .learning, nextReviewDate: base.addingTimeInterval(-60),
                  stability: 3.0, reviewCount: 1, modelContext: context)
        seedState(userId: userId, lemma: "other", status: .learning, nextReviewDate: base.addingTimeInterval(-30),
                  stability: 3.0, reviewCount: 1, modelContext: context)
        try context.save()

        let manager = SessionManager(modelContext: context, now: { base })
        manager.startSession(mode: .dueOnly)
        XCTAssertEqual(manager.currentCard?.lemma, "undoword")

        let token = try XCTUnwrap(manager.removeCurrentCardFromDeck())
        XCTAssertEqual(fetchState(userId: userId, lemma: "undoword", modelContext: context)?.status, .ignored)
        XCTAssertTrue(UserProfile.resolveActiveProfile(modelContext: context).ignoredWords.contains("undoword"))
        XCTAssertEqual(manager.currentCard?.lemma, "other")

        manager.undoRemoval(token)
        let restored = try XCTUnwrap(fetchState(userId: userId, lemma: "undoword", modelContext: context))
        XCTAssertEqual(restored.status, .learning)
        XCTAssertEqual(restored.nextReviewDate, base.addingTimeInterval(-60))
        XCTAssertFalse(UserProfile.resolveActiveProfile(modelContext: context).ignoredWords.contains("undoword"))
        XCTAssertEqual(manager.currentCard?.lemma, "undoword", "the card comes back where it was")
        XCTAssertEqual(manager.queue.count, 2)
    }

    private func XCTAssertEventually(_ manager: SessionManager, line: UInt = #line) async {
        let finished = await waitUntil { !manager.isSubmittingGrade }
        XCTAssertTrue(finished, "grade submission did not finish", line: line)
    }

    private func syncEvent(_ event: ReviewEvent) -> SyncReviewEvent {
        SyncReviewEvent(
            eventId: event.eventId, userId: event.userId, lemma: event.lemma, grade: event.grade,
            reviewDate: event.reviewDate, durationMs: event.durationMs, scheduledDays: event.scheduledDays,
            reviewState: event.reviewState, deviceId: event.deviceId, sourceReviewLogId: event.sourceReviewLogId
        )
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(LexicalSchemaV6.models)
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(
            for: schema,
            migrationPlan: LexicalMigrationPlan.self,
            configurations: [configuration]
        )
    }

    private func seedLexeme(_ lemma: String, modelContext: ModelContext) {
        modelContext.insert(
            LexemeDefinition(
                lemma: lemma,
                rank: 2500,
                basicMeaning: "Definition for \(lemma)",
                sampleSentence: "Sentence for \(lemma)."
            )
        )
    }

    private func seedState(
        userId: String,
        lemma: String,
        status: UserWordStatus,
        nextReviewDate: Date,
        stability: Double,
        reviewCount: Int,
        modelContext: ModelContext
    ) {
        let state = UserWordState(
            userId: userId,
            lemma: lemma,
            status: status,
            stability: stability,
            difficulty: 3.0,
            retrievability: 0.8,
            nextReviewDate: nextReviewDate,
            lastReviewDate: nextReviewDate.addingTimeInterval(-86_400),
            reviewCount: reviewCount
        )
        modelContext.insert(state)
    }

    private func fetchEvents(lemma: String, modelContext: ModelContext) throws -> [ReviewEvent] {
        let descriptor = FetchDescriptor<ReviewEvent>(
            predicate: #Predicate { event in
                event.lemma == lemma
            },
            sortBy: [SortDescriptor(\ReviewEvent.reviewDate, order: .forward)]
        )
        return try modelContext.fetch(descriptor)
    }

    private func fetchState(
        userId: String,
        lemma: String,
        modelContext: ModelContext
    ) -> UserWordState? {
        let key = UserWordState.makeKey(userId: userId, lemma: lemma)
        let descriptor = FetchDescriptor<UserWordState>(
            predicate: #Predicate { state in
                state.userLemmaKey == key
            }
        )
        return try? modelContext.fetch(descriptor).first
    }

    private func setPremium(modelContext: ModelContext) throws {
        let profile = UserProfile.resolveActiveProfile(modelContext: modelContext)
        profile.applySubscriptionTier(.premium, source: .localCache)
        try modelContext.save()
    }

    private func waitUntil(
        timeout: TimeInterval = 2.0,
        pollNanoseconds: UInt64 = 20_000_000,
        condition: @escaping @MainActor () -> Bool
    ) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() {
                return true
            }
            try? await Task.sleep(nanoseconds: pollNanoseconds)
        }
        return condition()
    }
}
