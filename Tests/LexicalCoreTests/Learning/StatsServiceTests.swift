import Foundation
import SwiftData
import XCTest
@testable import LexicalCore

@MainActor
final class StatsServiceTests: XCTestCase {
    private let activeUserDefaultsKey = UserProfile.activeUserDefaultsKey

    override func setUp() {
        super.setUp()
        clearActiveUserDefaults()
    }

    override func tearDown() {
        clearActiveUserDefaults()
        super.tearDown()
    }

    func testRetentionUsesFirstInteractiveAttemptPerLemmaDayAndIgnoresImplicit() throws {
        let container = try makeInMemoryContainer()
        let context = ModelContext(container)
        let userId = uniqueUserID(prefix: "stats.retention")
        context.insert(UserProfile(userId: userId))
        setActiveUser(userId)

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let day = Calendar.current.startOfDay(for: now)

        context.insert(
            ReviewEvent(
                userId: userId,
                lemma: "alpha",
                grade: 3,
                reviewDate: day.addingTimeInterval(9 * 3600),
                durationMs: 250,
                scheduledDays: 0.2,
                reviewState: ReviewEvent.implicitExposureState
            )
        )
        context.insert(
            ReviewEvent(
                userId: userId,
                lemma: "alpha",
                grade: 1,
                reviewDate: day.addingTimeInterval(10 * 3600),
                durationMs: 0,
                scheduledDays: 1.0,
                reviewState: ReviewEvent.sessionReviewState(for: 1)
            )
        )
        context.insert(
            ReviewEvent(
                userId: userId,
                lemma: "alpha",
                grade: 3,
                reviewDate: day.addingTimeInterval(10 * 3600 + 60),
                durationMs: 0,
                scheduledDays: 1.2,
                reviewState: ReviewEvent.sessionReviewState(for: 3)
            )
        )
        context.insert(
            ReviewEvent(
                userId: userId,
                lemma: "beta",
                grade: 3,
                reviewDate: day.addingTimeInterval(11 * 3600),
                durationMs: 0,
                scheduledDays: 2.0,
                reviewState: ReviewEvent.reviewState(for: 3)
            )
        )
        context.insert(
            ReviewEvent(
                userId: userId,
                lemma: "gamma",
                grade: 2,
                reviewDate: day.addingTimeInterval(12 * 3600),
                durationMs: 0,
                scheduledDays: 1.5,
                reviewState: ReviewEvent.sessionReviewState(for: 2)
            )
        )
        try context.save()

        let service = StatsService(modelContext: context)
        let retention = service.calculateRetentionRate(period: .week)
        XCTAssertEqual(retention, 1.0 / 3.0, accuracy: 0.0001)
    }

    func testAcquiredCountsOnlyFirstDurableExplicitSuccessInPeriod() throws {
        let container = try makeInMemoryContainer()
        let context = ModelContext(container)
        let userId = uniqueUserID(prefix: "stats.acquired")
        context.insert(UserProfile(userId: userId))
        setActiveUser(userId)

        let now = Date()
        let oldDate = Calendar.current.date(byAdding: .day, value: -40, to: now)!
        let recentDate = Calendar.current.date(byAdding: .day, value: -5, to: now)!

        context.insert(
            ReviewEvent(
                userId: userId,
                lemma: "old-lemma",
                grade: 3,
                reviewDate: oldDate,
                durationMs: 0,
                scheduledDays: 3.0,
                reviewState: ReviewEvent.reviewState(for: 3)
            )
        )
        context.insert(
            ReviewEvent(
                userId: userId,
                lemma: "new-lemma",
                grade: 4,
                reviewDate: recentDate,
                durationMs: 0,
                scheduledDays: 4.0,
                reviewState: ReviewEvent.reviewState(for: 4)
            )
        )
        context.insert(
            ReviewEvent(
                userId: userId,
                lemma: "session-only",
                grade: 4,
                reviewDate: recentDate,
                durationMs: 0,
                scheduledDays: 1.0,
                reviewState: ReviewEvent.sessionReviewState(for: 4)
            )
        )
        context.insert(
            ReviewEvent(
                userId: userId,
                lemma: "implicit-only",
                grade: 3,
                reviewDate: recentDate,
                durationMs: 200,
                scheduledDays: 0.2,
                reviewState: ReviewEvent.implicitExposureState
            )
        )
        try context.save()

        let service = StatsService(modelContext: context)
        XCTAssertEqual(service.fetchAcquired(period: .month), 1)
    }

    func testStreakIgnoresImplicitOnlyToday() throws {
        let container = try makeInMemoryContainer()
        let context = ModelContext(container)
        let userId = uniqueUserID(prefix: "stats.streak")
        context.insert(UserProfile(userId: userId))
        setActiveUser(userId)

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        let twoDaysAgo = calendar.date(byAdding: .day, value: -2, to: today)!

        context.insert(
            ReviewEvent(
                userId: userId,
                lemma: "noise",
                grade: 3,
                reviewDate: today.addingTimeInterval(10 * 3600),
                durationMs: 200,
                scheduledDays: 0.2,
                reviewState: ReviewEvent.implicitExposureState
            )
        )
        context.insert(
            ReviewEvent(
                userId: userId,
                lemma: "focus1",
                grade: 3,
                reviewDate: yesterday.addingTimeInterval(10 * 3600),
                durationMs: 0,
                scheduledDays: 1.0,
                reviewState: ReviewEvent.reviewState(for: 3)
            )
        )
        context.insert(
            ReviewEvent(
                userId: userId,
                lemma: "focus2",
                grade: 2,
                reviewDate: twoDaysAgo.addingTimeInterval(10 * 3600),
                durationMs: 0,
                scheduledDays: 1.0,
                reviewState: ReviewEvent.sessionReviewState(for: 2)
            )
        )
        try context.save()

        let service = StatsService(modelContext: context)
        XCTAssertEqual(service.calculateStreak(), 2)
    }

    func testHistoricalRetentionCurveReturnsValidPoints() throws {
        let container = try makeInMemoryContainer()
        let context = ModelContext(container)
        let userId = uniqueUserID(prefix: "stats.curve")
        context.insert(UserProfile(userId: userId))
        setActiveUser(userId)

        let state = UserWordState(
            userId: userId,
            lemma: "stability",
            status: .learning,
            stability: 10.0,
            difficulty: 3.0,
            retrievability: 1.0,
            reviewCount: 3
        )
        context.insert(state)
        try context.save()

        let service = StatsService(modelContext: context)
        XCTAssertTrue(service.historicalRetentionCurve(period: .week).isEmpty, "no reviews, no curve")

        context.insert(ReviewEvent(
            userId: userId, lemma: "stability", grade: 3, reviewDate: Date(), durationMs: 1, scheduledDays: 1,
            reviewState: ReviewEvent.reviewState(for: 3)
        ))
        try context.save()
        let curve = service.historicalRetentionCurve(period: .week)
        XCTAssertEqual(curve.count, 7)
        XCTAssertEqual(try XCTUnwrap(curve.last?.1), 100, accuracy: 0.001, "today's single Good review is 100% retention")
    }

    func testScenarioDailyRoutineThirtyDaysSnapshot() throws {
        let container = try makeInMemoryContainer()
        let context = ModelContext(container)
        let userId = uniqueUserID(prefix: "stats.scenario")
        context.insert(UserProfile(userId: userId))
        setActiveUser(userId)

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        for dayOffset in 0..<30 {
            let day = calendar.date(byAdding: .day, value: -dayOffset, to: today)!
            let dayKey = 30 - dayOffset

            // Simulate 3 article words added+reviewed with durable explicit success.
            for index in 1...3 {
                let lemma = "article-\(dayKey)-\(index)"
                context.insert(
                    UserWordState(
                        userId: userId,
                        lemma: lemma,
                        status: .learning,
                        stability: 120.0,
                        difficulty: 3.0,
                        retrievability: 0.9,
                        reviewCount: 1
                    )
                )
                context.insert(
                    ReviewEvent(
                        userId: userId,
                        lemma: lemma,
                        grade: 3,
                        reviewDate: day.addingTimeInterval(TimeInterval(8 + index) * 3600),
                        durationMs: 0,
                        scheduledDays: 1.0,
                        reviewState: ReviewEvent.reviewState(for: 3)
                    )
                )
            }

            // Simulate 2 additional reviewed words (session interactions).
            context.insert(
                ReviewEvent(
                    userId: userId,
                    lemma: "carry-\(dayKey)-1",
                    grade: 2,
                    reviewDate: day.addingTimeInterval(12 * 3600),
                    durationMs: 0,
                    scheduledDays: 1.0,
                    reviewState: ReviewEvent.sessionReviewState(for: 2)
                )
            )
            context.insert(
                ReviewEvent(
                    userId: userId,
                    lemma: "carry-\(dayKey)-2",
                    grade: 1,
                    reviewDate: day.addingTimeInterval(13 * 3600),
                    durationMs: 0,
                    scheduledDays: 1.0,
                    reviewState: ReviewEvent.sessionReviewState(for: 1)
                )
            )

            // Simulate 1 notification suggested word added to deck (no review yet).
            context.insert(
                UserWordState(
                    userId: userId,
                    lemma: "notif-\(dayKey)",
                    status: .learning
                )
            )
        }
        try context.save()

        let service = StatsService(modelContext: context)
        let snapshot = try service.loadSnapshot(period: .month)

        // 30 days * 3 durable explicit successes/day
        XCTAssertEqual(snapshot.acquiredCount, 90)
        // Per day 3 successful out of 5 interactive attempts => 60%
        XCTAssertEqual(snapshot.retentionRate, 0.6, accuracy: 0.0001)
        XCTAssertEqual(snapshot.streak, 30)
        XCTAssertEqual(snapshot.heatmap.count, StatsPeriod.month.days)
        XCTAssertEqual(snapshot.heatmap.filter { $0.count == 5 }.count, 30)

        print(
            """
            SCENARIO_SNAPSHOT \
            acquired=\(snapshot.acquiredCount) \
            retention=\(Int((snapshot.retentionRate * 100).rounded()))% \
            streak=\(snapshot.streak) \
            heatmapDaily=\(snapshot.heatmap.first?.count ?? 0) \
            curveDay0=\(String(format: "%.1f", snapshot.curvePoints[0].1)) \
            curveDay1=\(String(format: "%.1f", snapshot.curvePoints[1].1)) \
            curveDay9=\(String(format: "%.1f", snapshot.curvePoints[9].1))
            """
        )
    }

    func testNoEventsProducesAnEmptySnapshotNotASyntheticCurve() throws {
        let container = try makeInMemoryContainer()
        let context = ModelContext(container)
        let userId = uniqueUserID(prefix: "stats.empty")
        context.insert(UserProfile(userId: userId))
        try context.save()
        setActiveUser(userId)

        let snapshot = try StatsService(modelContext: context).loadSnapshot(period: .week)
        XCTAssertTrue(snapshot.curvePoints.isEmpty, "no upward trend is invented")
        XCTAssertEqual(snapshot.acquiredCount, 0)
        XCTAssertEqual(snapshot.retentionRate, 0)
        XCTAssertTrue(snapshot.isEmpty)
        XCTAssertEqual(snapshot.heatmap.count, StatsPeriod.week.days)
    }

    func testFetchFailureThrowsInsteadOfFabricating() throws {
        struct Boom: Error {}
        let container = try makeInMemoryContainer()
        let context = ModelContext(container)
        let userId = uniqueUserID(prefix: "stats.failure")
        context.insert(UserProfile(userId: userId))
        try context.save()
        setActiveUser(userId)

        let service = StatsService(modelContext: context, eventSource: { _ in throw Boom() })
        XCTAssertThrowsError(try service.loadSnapshot(period: .week)) { error in
            XCTAssertEqual(error as? StatsServiceError, .fetchFailed("Boom"))
        }
        XCTAssertTrue(service.historicalRetentionCurve(period: .week).isEmpty, "legacy accessor degrades to empty, not a fake curve")
    }

    func testTotalAcquiredUsesTheSharedAcquisitionRule() throws {
        let container = try makeInMemoryContainer()
        let context = ModelContext(container)
        let userId = uniqueUserID(prefix: "stats.rule")
        let profile = UserProfile(userId: userId)
        profile.markIgnored("dropped")
        context.insert(profile)
        // A state with reviews but only Hard grades is not acquired.
        context.insert(UserWordState(userId: userId, lemma: "hardonly", status: .learning, reviewCount: 3))
        for (lemma, grade) in [("hardonly", 2), ("dropped", 4), ("kept", 3)] {
            context.insert(ReviewEvent(
                userId: userId, lemma: lemma, grade: grade, durationMs: 1, scheduledDays: 1,
                reviewState: ReviewEvent.reviewState(for: grade)
            ))
        }
        try context.save()
        setActiveUser(userId)

        XCTAssertEqual(StatsService(modelContext: context).fetchTotalAcquired(), 1)
    }

    private func makeInMemoryContainer() throws -> ModelContainer {
        let schema = Schema(LexicalSchemaV5.models)
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    private func setActiveUser(_ userId: String) {
        let defaults = UserDefaults(suiteName: Persistence.appGroupIdentifier) ?? .standard
        defaults.set(userId, forKey: activeUserDefaultsKey)
    }

    private func clearActiveUserDefaults() {
        let defaults = UserDefaults(suiteName: Persistence.appGroupIdentifier) ?? .standard
        defaults.removeObject(forKey: activeUserDefaultsKey)
    }

    private func uniqueUserID(prefix: String) -> String {
        "\(prefix).\(UUID().uuidString)"
    }
}
