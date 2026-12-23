import XCTest

final class TypographyTokenTests: XCTestCase {
    func testTypographyUsesStrictSystemDefaultDesign() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let typographyPath = root.appendingPathComponent("Sources/LexicalCore/DesignSystem/Tokens/Typography.swift")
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

    /// Fixed point sizes ignore Dynamic Type; UI code goes through
    /// `scaledSystemFont` or text styles instead.
    func testUISourcesNeverUseFixedSystemFontSizes() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let manager = FileManager.default
        var offenders: [String] = []
        for folder in ["Sources/Lexical", "Sources/LexicalCore/DesignSystem", "Sources/LexicalWidget"] {
            let base = root.appendingPathComponent(folder)
            guard let files = manager.enumerator(at: base, includingPropertiesForKeys: nil) else { continue }
            for case let file as URL in files where file.pathExtension == "swift" {
                let source = try String(contentsOf: file, encoding: .utf8)
                if source.contains(".system(size:") || source.contains(".display(size:") {
                    offenders.append(file.lastPathComponent)
                }
            }
        }
        XCTAssertEqual(offenders, [], "fixed font sizes found in: \(offenders)")
    }
}
