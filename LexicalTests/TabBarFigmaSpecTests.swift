import XCTest
@testable import Lexical
@testable import LexicalCore

final class TabBarFigmaSpecTests: XCTestCase {
    func testBottomNavGeometryUsesSystemLikeSizing() {
        let spec = TabBarFigmaSpec()

        XCTAssertEqual(spec.contentHeight, 83, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(spec.minimumHitTarget, 44)
        XCTAssertEqual(spec.topCornerRadius, 16, accuracy: 0.001)
        XCTAssertEqual(spec.iconSize, 24, accuracy: 0.001)
        XCTAssertEqual(spec.selectionDuration, MotionTokens.quick, accuracy: 0.0001)
    }

    func testBottomNavStrokePaletteUsesAccessibleContrast() {
        let spec = TabBarFigmaSpec()

        XCTAssertEqual(spec.borderLineWidth, 0.5, accuracy: 0.001)
        // Dimming the unselected label dropped it below 4.5:1; selection is
        // carried by the filled glyph and label weight instead.
        XCTAssertEqual(spec.unselectedOpacity, 1, accuracy: 0.001)
        XCTAssertEqual(spec.selectedOpacity, 1, accuracy: 0.001)
    }
}
