import XCTest
@testable import Lexical
@testable import LexicalCore

final class ExploreFigmaSpecTests: XCTestCase {
    func testTypographyMatchesFigmaValues() {
        let spec = ExploreVisualSpec()

        XCTAssertEqual(spec.titleFontSize, 32, accuracy: 0.001)
        XCTAssertEqual(spec.subtitleFontSize, 16, accuracy: 0.001)
        XCTAssertEqual(spec.rootPrimaryFontSize, 16, accuracy: 0.001)
        XCTAssertEqual(spec.rootSecondaryFontSize, 11, accuracy: 0.001)
        XCTAssertEqual(spec.leafFontSize, 11, accuracy: 0.001)
    }

    func testHeaderAndStyleConstantsMatchFigmaIntent() {
        let spec = ExploreVisualSpec()

        XCTAssertEqual(spec.titleText, "Explore")
        XCTAssertEqual(spec.subtitleText, "Daily word families for you")
        XCTAssertEqual(spec.lightBackgroundHex, "F5F5F7")
        XCTAssertEqual(spec.connectorLineWidth, 1.25, accuracy: 0.0001)
        XCTAssertEqual(spec.knownHex, "34C759")
        XCTAssertEqual(spec.learningHex, "FF9500")
        XCTAssertEqual(spec.newHex, "FF2D55")
        XCTAssertEqual(spec.rootHex, "5E5CE6")
    }

    func testRootDefaultsMatchFigmaReference() {
        let spec = ExploreVisualSpec()

        XCTAssertEqual(spec.rootLabel, "spec")
        XCTAssertEqual(spec.rootMeaning, "A morphological root tied to seeing, looking, and observation.")
        assertPoint(spec.rootPosition, equals: CGPoint(x: 0.50, y: 0.4432))
        XCTAssertEqual(spec.rootDiameter, 108, accuracy: 0.001)
    }

    func testLeafSlotsMatchFigmaReference() {
        let spec = ExploreVisualSpec()

        XCTAssertEqual(spec.leafSlots.count, 6)

        XCTAssertEqual(spec.leafSlots[0].label, "Spectator")
        assertPoint(spec.leafSlots[0].position, equals: CGPoint(x: 0.3143, y: 0.1473))
        XCTAssertEqual(spec.leafSlots[0].diameter, 78, accuracy: 0.001)

        XCTAssertEqual(spec.leafSlots[1].label, "Retrospect")
        assertPoint(spec.leafSlots[1].position, equals: CGPoint(x: 0.6985, y: 0.1787))
        XCTAssertEqual(spec.leafSlots[1].diameter, 90, accuracy: 0.001)

        XCTAssertEqual(spec.leafSlots[2].label, "Spectacle")
        assertPoint(spec.leafSlots[2].position, equals: CGPoint(x: 0.1710, y: 0.3260))
        XCTAssertEqual(spec.leafSlots[2].diameter, 78, accuracy: 0.001)

        XCTAssertEqual(spec.leafSlots[3].label, "Conspicuous")
        assertPoint(spec.leafSlots[3].position, equals: CGPoint(x: 0.7868, y: 0.5615))
        XCTAssertEqual(spec.leafSlots[3].diameter, 84, accuracy: 0.001)

        XCTAssertEqual(spec.leafSlots[4].label, "Perspective")
        assertPoint(spec.leafSlots[4].position, equals: CGPoint(x: 0.2114, y: 0.6323))
        XCTAssertEqual(spec.leafSlots[4].diameter, 90, accuracy: 0.001)

        XCTAssertEqual(spec.leafSlots[5].label, "Inspect")
        assertPoint(spec.leafSlots[5].position, equals: CGPoint(x: 0.4908, y: 0.7367))
        XCTAssertEqual(spec.leafSlots[5].diameter, 78, accuracy: 0.001)
    }

    func testStatusRoleMappingDefaultsToNew() {
        XCTAssertEqual(ExploreVisualSpec.glassRole(for: UserWordStatus.known), GlassNodeRole.known)
        XCTAssertEqual(ExploreVisualSpec.glassRole(for: UserWordStatus.learning), GlassNodeRole.learning)
        XCTAssertEqual(ExploreVisualSpec.glassRole(for: UserWordStatus.new), GlassNodeRole.new)
        XCTAssertEqual(ExploreVisualSpec.glassRole(for: UserWordStatus.ignored), GlassNodeRole.unknown)
        XCTAssertEqual(ExploreVisualSpec.glassRole(for: nil), GlassNodeRole.new)
    }

    private func assertPoint(_ lhs: CGPoint, equals rhs: CGPoint, line: UInt = #line) {
        XCTAssertEqual(lhs.x, rhs.x, accuracy: 0.0001, line: line)
        XCTAssertEqual(lhs.y, rhs.y, accuracy: 0.0001, line: line)
    }
}
