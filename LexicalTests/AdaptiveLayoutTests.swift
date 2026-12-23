import XCTest
import LexicalCore

/// Split View cannot be driven from XCTest, so the width policy is checked at
/// the widths each window size gives the Reading grid (window minus 32pt padding).
final class AdaptiveLayoutTests: XCTestCase {
    private func gridWidth(forWindow width: CGFloat) -> CGFloat {
        min(width - 32, AdaptiveLayout.contentWidth - 32)
    }

    func testReadingGridColumnsFollowTheWindowWidth() {
        XCTAssertEqual(AdaptiveLayout.cardColumnCount(for: gridWidth(forWindow: 393)), 1, "iPhone")
        XCTAssertEqual(AdaptiveLayout.cardColumnCount(for: gridWidth(forWindow: 320)), 1, "iPad one-third split")
        XCTAssertEqual(AdaptiveLayout.cardColumnCount(for: gridWidth(forWindow: 507)), 1, "iPad one-half split")
        XCTAssertEqual(AdaptiveLayout.cardColumnCount(for: gridWidth(forWindow: 820)), 2, "iPad 11-inch portrait")
        XCTAssertEqual(AdaptiveLayout.cardColumnCount(for: gridWidth(forWindow: 1180)), 3, "iPad 11-inch landscape")
        XCTAssertEqual(AdaptiveLayout.cardColumnCount(for: gridWidth(forWindow: 1366)), 3, "iPad 13-inch landscape")
    }

    func testLimitsKeepCompactWindowsFullWidth() {
        // Every compact width (one-third split, iPhone) is below each cap, so
        // compact layouts are unchanged by the regular-width limits.
        XCTAssertGreaterThan(AdaptiveLayout.readableWidth, 507)
        XCTAssertLessThan(AdaptiveLayout.readableWidth, AdaptiveLayout.contentWidth)
        XCTAssertLessThanOrEqual(AdaptiveLayout.cardMinimumWidth, gridWidth(forWindow: 320), "a one-third split still fits one card")
    }
}
