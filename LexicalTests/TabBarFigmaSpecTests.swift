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
        XCTAssertGreaterThan(spec.selectedOpacity, spec.unselectedOpacity)
    }
}
