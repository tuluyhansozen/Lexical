import XCTest
@testable import LexicalCore

final class MotionTokenTests: XCTestCase {
    func testMotionDurationsStayInsideQuietRange() {
        XCTAssertEqual(MotionTokens.quick, 0.18, accuracy: 0.0001)
        XCTAssertEqual(MotionTokens.standard, 0.22, accuracy: 0.0001)
        XCTAssertEqual(MotionTokens.emphasis, 0.24, accuracy: 0.0001)

        XCTAssertGreaterThanOrEqual(MotionTokens.quick, 0.18)
        XCTAssertLessThanOrEqual(MotionTokens.emphasis, 0.24)
    }
}
