import XCTest

final class TypographyTokenTests: XCTestCase {
    func testTypographyUsesStrictSystemDefaultDesign() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let typographyPath = root.appendingPathComponent("LexicalCore/DesignSystem/Typography.swift")
        let source = try String(contentsOf: typographyPath, encoding: .utf8)

        XCTAssertTrue(
            source.contains("design: .default"),
            "Typography tokens must use SF Pro default design."
        )
        XCTAssertFalse(
            source.contains("design: .rounded"),
            "Core typography must not use rounded decorative design."
        )
        XCTAssertTrue(
            source.contains("design: .serif"),
            "Display typography uses serif design (New York) for literary character."
        )
    }
}
