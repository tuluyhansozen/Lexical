import Foundation
import XCTest
import LexicalCore
@testable import Lexical

final class LocalizationTests: XCTestCase {
    private let catalogs = [
        "Sources/Lexical/Resources/Localizable.xcstrings",
        "Sources/LexicalCore/Resources/Localizable.xcstrings",
        "Sources/LexicalWidget/Resources/Localizable.xcstrings"
    ]

    /// Stale keys mean the source dropped a string without the catalog noticing;
    /// every plural needs both English forms.
    func testCatalogsHaveNoStaleEntriesAndCompletePlurals() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        for path in catalogs {
            let data = try Data(contentsOf: root.appendingPathComponent(path))
            let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
            XCTAssertEqual(catalog["sourceLanguage"] as? String, "en", path)
            let strings = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]], path)
            XCTAssertFalse(strings.isEmpty, "\(path) is empty")
            for (key, entry) in strings {
                XCTAssertNotEqual(entry["extractionState"] as? String, "stale", "\(path): stale key \(key)")
                let english = (entry["localizations"] as? [String: Any])?["en"] as? [String: Any]
                if let plural = (english?["variations"] as? [String: Any])?["plural"] as? [String: Any] {
                    XCTAssertNotNil(plural["one"], "\(path): \(key) lacks the singular")
                    XCTAssertNotNil(plural["other"], "\(path): \(key) lacks the plural")
                }
            }
        }
    }

    func testPlaceholderPromptDetectionFollowsTheLocalizedTemplate() {
        XCTAssertTrue(ReviewCard.isPlaceholderPrompt(ReviewCard.placeholderPrompt(for: "lucid")))
        XCTAssertFalse(ReviewCard.isPlaceholderPrompt("Use lucid prose in a sentence of your own."))
    }

    func testInterestTagsStayStableWhileNamesLocalize() {
        XCTAssertEqual(Set(InterestCatalog.all.map(\.id)).count, InterestCatalog.all.count, "tags are unique")
        XCTAssertTrue(InterestCatalog.all.contains { $0.title == "Artificial Intelligence" }, "stored tags stay English")
        XCTAssertEqual(InterestCatalog.displayTitle(for: "My own topic"), "My own topic", "custom tags show as typed")
    }

    #if canImport(UIKit)
    /// Only the Xcode build compiles String Catalogs (SwiftPM copies them), so
    /// plural resolution is checked in the iOS-hosted run.
    func testPluralsResolveFromTheAppAndLexicalCoreBundles() {
        XCTAssertEqual(String(localized: "\(1) reviews"), "1 review")
        XCTAssertEqual(String(localized: "\(4) reviews"), "4 reviews")
        XCTAssertEqual(String(localized: "You have \(1) cards due for review.", bundle: .lexicalCore), "You have 1 card due for review.")
        XCTAssertEqual(String(localized: "You have \(2) cards due for review.", bundle: .lexicalCore), "You have 2 cards due for review.")
    }

    func testLexicalCoreResolvesFromItsOwnBundle() {
        XCTAssertNotEqual(Bundle.lexicalCore.bundleURL, Bundle.main.bundleURL)
        XCTAssertNotNil(Bundle.lexicalCore.url(forResource: "Localizable", withExtension: "stringsdict"))
    }
    #endif
}
