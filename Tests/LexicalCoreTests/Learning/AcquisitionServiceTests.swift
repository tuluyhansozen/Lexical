import Foundation
import SwiftData
import XCTest
@testable import LexicalCore

final class AcquisitionServiceTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_720_000_000)

    func testFirstExplicitGoodOrEasyPerLemmaIsTheAcquisition() {
        let events = [
            event("spectator", grade: 2, at: 0, state: ReviewEvent.reviewState(for: 2)),      // Hard: no
            event("spectator", grade: 3, at: 60, state: ReviewEvent.reviewState(for: 3)),     // first Good: yes
            event("spectator", grade: 4, at: 120, state: ReviewEvent.reviewState(for: 4)),    // later: ignored
            event("orbit", grade: 1, at: 0, state: ReviewEvent.reviewState(for: 1)),          // Again: no
            event("ember", grade: 4, at: 30, state: ReviewEvent.sessionReviewState(for: 4)),  // session: no
            event("aurora", grade: 3, at: 30, state: ReviewEvent.implicitExposureState),      // implicit: no
            event("nuance", grade: 4, at: 200, state: ReviewEvent.reviewState(for: 4))
        ]
        let acquisitions = AcquisitionService.acquisitions(from: events, ignoredLemmas: [])
        XCTAssertEqual(acquisitions.map(\.lemma), ["spectator", "nuance"], "sorted by date")
        XCTAssertEqual(acquisitions.first?.acquiredAt, base.addingTimeInterval(60))
    }

    func testDuplicateSyncEventsAndIgnoredWordsNeverAcquire() {
        let duplicate = event("spectator", grade: 3, at: 60, state: ReviewEvent.reviewState(for: 3), id: "same-id")
        let events = [
            duplicate,
            event("spectator", grade: 3, at: 60, state: ReviewEvent.reviewState(for: 3), id: "same-id"),
            event("ignoredword", grade: 4, at: 10, state: ReviewEvent.reviewState(for: 4))
        ]
        let acquisitions = AcquisitionService.acquisitions(from: events, ignoredLemmas: ["ignoredword"])
        XCTAssertEqual(acquisitions.count, 1)
        XCTAssertEqual(acquisitions.first?.lemma, "spectator")
    }

    func testSummaryCacheRepairsFromEventsAndAdvancesOnNewAcquisition() throws {
        let suite = "acquisition-cache-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let cache = AcquisitionSummaryCache(defaults: defaults)
        XCTAssertNil(cache.read(userId: "u1"))

        let acquisitions = [
            Acquisition(lemma: "spectator", acquiredAt: base),
            Acquisition(lemma: "nuance", acquiredAt: base.addingTimeInterval(200))
        ]
        cache.write(userId: "u1", acquisitions: acquisitions)
        XCTAssertEqual(cache.read(userId: "u1"), AcquisitionSummary(count: 2, latestAcquiredAt: base.addingTimeInterval(200)))
        XCTAssertNil(cache.read(userId: "someone-else"), "a summary belongs to one learner")

        cache.noteAcquisition(userId: "u1", at: base.addingTimeInterval(500))
        XCTAssertEqual(cache.read(userId: "u1"), AcquisitionSummary(count: 3, latestAcquiredAt: base.addingTimeInterval(500)))
        cache.noteAcquisition(userId: "u1", at: base.addingTimeInterval(100))
        XCTAssertEqual(cache.read(userId: "u1")?.latestAcquiredAt, base.addingTimeInterval(500), "watermark never moves backwards")
    }

    func testRepairFromContextUsesTheSameRuleAsStats() throws {
        let container = try ModelContainer(
            for: Schema(LexicalSchemaV6.models),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)]
        )
        let context = ModelContext(container)
        let profile = UserProfile(userId: "repair.user")
        profile.markIgnored("ignoredword")
        context.insert(profile)
        for row in [
            event("spectator", grade: 3, at: 0, state: ReviewEvent.reviewState(for: 3), userId: "repair.user"),
            event("ignoredword", grade: 4, at: 0, state: ReviewEvent.reviewState(for: 4), userId: "repair.user"),
            event("orbit", grade: 2, at: 0, state: ReviewEvent.reviewState(for: 2), userId: "repair.user")
        ] { context.insert(row) }
        try context.save()

        let suite = "acquisition-repair-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let cache = AcquisitionSummaryCache(defaults: defaults)
        let summary = try cache.repair(userId: "repair.user", modelContext: context)
        XCTAssertEqual(summary.count, 1)
        XCTAssertEqual(try AcquisitionService().acquisitions(userId: "repair.user", modelContext: context).count, 1)
    }

    private func event(
        _ lemma: String, grade: Int, at offset: TimeInterval, state: String, id: String = UUID().uuidString, userId: String = "u1"
    ) -> ReviewEvent {
        ReviewEvent(
            eventId: id, userId: userId, lemma: lemma, grade: grade,
            reviewDate: base.addingTimeInterval(offset), durationMs: 100, scheduledDays: 1, reviewState: state
        )
    }
}
