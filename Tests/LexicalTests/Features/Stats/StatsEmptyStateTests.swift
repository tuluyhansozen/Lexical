import XCTest
import LexicalCore
@testable import Lexical

final class StatsEmptyStateTests: XCTestCase {
    func testEmptyCTAOnlyAppearsForAGenuinelyEmptyLoad() {
        XCTAssertFalse(StatsLoadState.loading.showsEmptyCTA)
        XCTAssertFalse(StatsLoadState.failed("fetch failed").showsEmptyCTA)
        XCTAssertTrue(StatsLoadState.empty.showsEmptyCTA)
        let snapshot = StatsSnapshot(
            acquiredCount: 1, todayAcquired: 0, periodAcquired: 1, retentionRate: 0.5, streak: 1,
            curvePoints: [(0, 50)], heatmap: []
        )
        XCTAssertFalse(StatsLoadState.loaded(snapshot).showsEmptyCTA)
        XCTAssertNil(StatsLoadState.loading.snapshot)
        XCTAssertEqual(StatsLoadState.loaded(snapshot).snapshot?.acquiredCount, 1)
    }

    func testShowsEmptyStateWhenNoAcquiredAndNoActivity() {
        let state = StatsEmptyState.evaluate(
            acquiredCount: 0,
            heatmapTotal: 0,
            curvePoints: []
        )

        XCTAssertTrue(state.showEmptyState)
        XCTAssertEqual(state.ctaTitle, "Start Practice")
    }

    func testHidesEmptyStateWhenThereIsAnyActivity() {
        let state = StatsEmptyState.evaluate(
            acquiredCount: 0,
            heatmapTotal: 1,
            curvePoints: [(0, 0)]
        )

        XCTAssertFalse(state.showEmptyState)
    }
}
