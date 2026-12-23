import XCTest
import SwiftUI
@testable import LexicalCore

final class DesignTokenConsistencyTests: XCTestCase {
    func testLayoutTokensMatchEightPointGrid() {
        XCTAssertEqual(LayoutTokens.spacing8, 8)
        XCTAssertEqual(LayoutTokens.spacing16, 16)
        XCTAssertEqual(LayoutTokens.spacing20, 20)
        XCTAssertEqual(LayoutTokens.spacing24, 24)
        XCTAssertEqual(LayoutTokens.spacing32, 32)
    }

    func testRadiusTokensUseSingleFamily() {
        XCTAssertEqual(LayoutTokens.cardRadius, 16)
        XCTAssertEqual(LayoutTokens.controlRadius, 12)
        XCTAssertEqual(LayoutTokens.sheetRadius, 20)
    }

    func testShadowTokensAreSubtle() {
        XCTAssertLessThanOrEqual(LayoutTokens.cardShadow.colorOpacity, 0.12)
        XCTAssertLessThanOrEqual(LayoutTokens.sheetShadow.colorOpacity, 0.14)
        XCTAssertGreaterThan(LayoutTokens.cardShadow.radius, 0)
        XCTAssertGreaterThan(LayoutTokens.sheetShadow.radius, 0)
    }

    func testButtonTokensKeepMinimumHitTarget() {
        XCTAssertGreaterThanOrEqual(AppButtonTokens.minimumHitTarget, 44)
    }

    func testSurfaceStylesAlwaysApplyStrokeAndShadow() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let surfacePath = root.appendingPathComponent("Sources/LexicalCore/DesignSystem/Components/AppSurfaceStyles.swift")
        let source = try String(contentsOf: surfacePath, encoding: .utf8)

        XCTAssertTrue(source.contains(".stroke("), "Surface styles must include subtle separators.")
        XCTAssertTrue(source.contains(".shadow("), "Surface styles must include subtle shadow.")
    }

    func testSemanticColorTokensExist() {
        _ = Color.uiBackground
        _ = Color.uiSurface
        _ = Color.uiSurfaceElevated
        _ = Color.uiSeparator
        _ = Color.uiTextPrimary
        _ = Color.uiTextSecondary
        _ = Color.uiTextTertiary
        _ = Color.uiAccentPrimary
        _ = Color.uiControlBorder
        _ = Color.onGradeFill
        _ = Color.destructiveText
    }
}
