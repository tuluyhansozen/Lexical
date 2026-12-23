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

extension MotionTokenTests {
    func testReduceMotionRemovesAnimationsAndSprings() {
        XCTAssertNil(MotionTokens.animation(reduceMotion: true))
        XCTAssertNil(MotionTokens.spring(reduceMotion: true))
        XCTAssertNotNil(MotionTokens.animation(reduceMotion: false))
        XCTAssertNotNil(MotionTokens.spring(reduceMotion: false))
    }
}
