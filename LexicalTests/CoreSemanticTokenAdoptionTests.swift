import XCTest

final class CoreSemanticTokenAdoptionTests: XCTestCase {
    private let coreFiles: [String] = [
        "Lexical/Features/Common/CustomTabBar.swift",
        "Lexical/Features/Home/HomeFeedView.swift",
        "Lexical/Features/Home/ArticleCardView.swift",
        "Lexical/Features/Explore/ExploreView.swift",
        "Lexical/Features/Explore/ExploreVisualSpec.swift",
        "Lexical/Features/Reader/ReaderView.swift",
        "Lexical/Features/Reader/ReaderTextView.swift",
        "Lexical/Features/Review/ReviewSessionView.swift",
        "Lexical/Features/Review/SingleCardPromptView.swift",
        "Lexical/Features/Review/WordDetailSheet.swift",
        "Lexical/Features/Review/RecallComponents.swift",
        "Lexical/Features/Review/RecallFigmaSpec.swift",
        "Lexical/Features/Review/FlashcardView.swift",
        "Lexical/Features/Dashboard/StatsView.swift",
        "Lexical/Features/Dashboard/ActivityGridWeek.swift",
        "Lexical/Features/Dashboard/ActivityGridMonth.swift",
        "Lexical/Features/Dashboard/ActivityGridYear.swift",
        "Lexical/Features/Settings/SettingsView.swift",
    ]

    private let forbiddenPatterns: [String] = [
        "Color(hex:",
        ".sonPrimary",
        ".sonCloud",
        ".sonMidnight",
        ".sonCharcoal",
        ".adaptiveBackground",
        ".adaptiveSurface",
        ".adaptiveSurfaceElevated",
        ".adaptiveText",
        ".adaptiveTextSecondary",
        ".adaptiveBorder",
    ]

    func testCoreScreensAvoidLegacyAndLiteralColorAccess() throws {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        for relativePath in coreFiles {
            let fileURL = repoRoot.appendingPathComponent(relativePath)
            let source = try String(contentsOf: fileURL, encoding: .utf8)
            for pattern in forbiddenPatterns {
                XCTAssertFalse(
                    source.contains(pattern),
                    "Found forbidden pattern '\(pattern)' in \(relativePath)"
                )
            }
        }
    }
}
