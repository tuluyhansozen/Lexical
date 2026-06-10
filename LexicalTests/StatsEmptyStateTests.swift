import XCTest
@testable import Lexical

final class StatsEmptyStateTests: XCTestCase {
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
