import XCTest

final class CoreSemanticTokenAdoptionTests: XCTestCase {
    private let coreFiles: [String] = [
        "Sources/Lexical/Navigation/CustomTabBar.swift",
        "Sources/Lexical/Features/Home/HomeFeedView.swift",
        "Sources/Lexical/Features/Home/ArticleCardView.swift",
        "Sources/Lexical/Features/Explore/ExploreView.swift",
        "Sources/Lexical/Features/Explore/ExploreVisualSpec.swift",
        "Sources/Lexical/Features/Reader/ReaderView.swift",
        "Sources/Lexical/Features/Reader/ReaderTextView.swift",
        "Sources/Lexical/Features/Review/ReviewSessionView.swift",
        "Sources/Lexical/Features/Review/SingleCardPromptView.swift",
        "Sources/Lexical/Features/Review/WordDetailSheet.swift",
        "Sources/Lexical/Features/Review/RecallComponents.swift",
        "Sources/Lexical/Features/Review/RecallFigmaSpec.swift",
        "Sources/Lexical/Features/Review/FlashcardView.swift",
        "Sources/Lexical/Features/Stats/StatsView.swift",
        "Sources/Lexical/Features/Stats/ActivityGridWeek.swift",
        "Sources/Lexical/Features/Stats/ActivityGridMonth.swift",
        "Sources/Lexical/Features/Stats/ActivityGridYear.swift",
        "Sources/Lexical/Features/Settings/SettingsView.swift",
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
