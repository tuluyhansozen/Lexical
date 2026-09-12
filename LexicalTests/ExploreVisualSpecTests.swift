import SwiftUI
import XCTest
import LexicalCore
@testable import Lexical

final class ExploreVisualSpecTests: XCTestCase {
    func testConnectorAndLabelContrastTokensAreRaised() {
        let spec = ExploreVisualSpec()
        XCTAssertGreaterThanOrEqual(spec.connectorLineWidth, 1.2)
        XCTAssertGreaterThanOrEqual(spec.connectorOpacity, 0.75)
        XCTAssertGreaterThanOrEqual(spec.leafFontSize, 9)
    }

    func testLabelPolicyKeepsFullLabelAtRegularTypeSizes() {
        XCTAssertEqual(
            ExploreNodeLabelPolicy.renderedLabel(
                for: "retrospective",
                dynamicTypeSize: DynamicTypeSize.large
            ),
            "Retrospective"
        )
    }

    func testLabelPolicyAbbreviatesAtAccessibilitySizes() {
        XCTAssertEqual(
            ExploreNodeLabelPolicy.renderedLabel(
                for: "retrospective",
                dynamicTypeSize: DynamicTypeSize.accessibility3
            ),
            "Retrosp…"
        )
    }

    func testAccessibilityLabelAlwaysUsesFullWord() {
        XCTAssertEqual(
            ExploreNodeLabelPolicy.accessibilityLabel(for: "retrospective"),
            "Retrospective"
        )
    }

    func testAccessibilityModeFallsBackToListForReduceMotion() {
        XCTAssertEqual(
            ExploreAccessibilityMode.resolve(
                reduceMotion: true,
                dynamicTypeSize: DynamicTypeSize.large
            ),
            ExploreAccessibilityMode.list
        )
    }

    func testAccessibilityModeFallsBackToListForAccessibilityTypeSizes() {
        XCTAssertEqual(
            ExploreAccessibilityMode.resolve(
                reduceMotion: false,
                dynamicTypeSize: DynamicTypeSize.accessibility2
            ),
            ExploreAccessibilityMode.list
        )
    }

    func testNodeTextMeetsWCAGContrastInBothSchemes() {
        for palette in [ExploreNodePalette.light, ExploreNodePalette.dark] {
            XCTAssertGreaterThanOrEqual(
                WCAGContrast.ratio(palette.rootText, over: palette.rootFill), 4.5, "root label \(palette)"
            )
            XCTAssertGreaterThanOrEqual(
                WCAGContrast.ratio(palette.rootSubtitle, over: palette.rootFill), 4.5, "10pt 'root' subtitle \(palette)"
            )
            XCTAssertGreaterThanOrEqual(
                WCAGContrast.ratio(palette.leafText, over: palette.leafFill), 4.5, "9pt leaf label \(palette)"
            )
        }
    }

    func testGraphTransformClampsScaleAndOffset() {
        let canvas = CGSize(width: 400, height: 600)
        let tooSmall = ExploreGraphTransform.clamped(scale: 0.1, offset: .zero, canvas: canvas)
        XCTAssertEqual(tooSmall.scale, ExploreGraphTransform.scaleRange.lowerBound)
        let tooLarge = ExploreGraphTransform.clamped(scale: 9, offset: CGSize(width: 5_000, height: -5_000), canvas: canvas)
        XCTAssertEqual(tooLarge.scale, ExploreGraphTransform.scaleRange.upperBound)
        XCTAssertLessThanOrEqual(abs(tooLarge.offset.width), canvas.width * tooLarge.scale)
        XCTAssertLessThanOrEqual(abs(tooLarge.offset.height), canvas.height * tooLarge.scale)
        let identity = ExploreGraphTransform.clamped(scale: 1, offset: CGSize(width: 300, height: 300), canvas: canvas)
        XCTAssertEqual(identity.offset.width, ExploreGraphTransform.panSlack, "an unscaled graph only pans by the slack")
        XCTAssertEqual(ExploreGraphTransform(), ExploreGraphTransform.clamped(scale: 1, offset: .zero, canvas: canvas))
    }

    func testRootDetailIsExplanatoryAndNotActionable() {
        let detail = ExploreNodeDetail.rootDetail(root: "spec", meaning: "seeing, looking")
        XCTAssertFalse(detail.allowsAddToDeck)
        XCTAssertTrue(WordDetailData(lemma: "spectator", partOfSpeech: nil, definition: nil, synonyms: [], sentences: []).allowsAddToDeck)
        XCTAssertEqual(detail.lemma, "spec")
        XCTAssertEqual(detail.partOfSpeech, "root")
        XCTAssertEqual(detail.definition, "seeing, looking")
        XCTAssertTrue(detail.sentences.isEmpty)
    }

    func testAccessibilityModeKeepsGraphForStandardType() {
        XCTAssertEqual(
            ExploreAccessibilityMode.resolve(
                reduceMotion: false,
                dynamicTypeSize: DynamicTypeSize.large
            ),
            ExploreAccessibilityMode.graph
        )
    }
}
