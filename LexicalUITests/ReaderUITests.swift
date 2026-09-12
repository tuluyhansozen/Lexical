import XCTest

final class ReaderUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testReaderIsOneNativeTextViewAndAnyLexicalWordOpensDetails() {
        let app = launchReader()
        let text = app.textViews["reader.text"]
        XCTAssertTrue(text.waitForExistence(timeout: 15))
        XCTAssertEqual(app.textViews.count, 1, "the article is one native text element, not one element per word")
        XCTAssertTrue((text.value as? String ?? "").contains("retrieval-first"), "native text keeps the full article readable")

        // Probe along the first line until a lexical word opens the sheet. The
        // fixture opens with "In this reading, we explore…": function words and
        // punctuation must do nothing, the first lexical word must open details.
        let title = app.staticTexts["wordinfo.title"]
        var openedWord: String?
        for dx in stride(from: 8, through: 260, by: 18) {
            text.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: dx, dy: 27)).tap()
            if title.waitForExistence(timeout: 1.2) {
                openedWord = title.label.lowercased()
                break
            }
        }
        let opened = try? XCTUnwrap(openedWord, "a lexical word on the first line must open word details")
        XCTAssertFalse(["in", "this", "we"].contains(opened ?? ""), "function words never open details")
        XCTAssertTrue(app.buttons["wordinfo.addToDeckButton"].exists, "non-focus words are actionable too")
    }

    func testAccessibilityTextSizeKeepsOneNativeTextViewWithFullArticle() {
        let app = launchReader(extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"
        ])
        let text = app.textViews["reader.text"]
        XCTAssertTrue(text.waitForExistence(timeout: 15))
        XCTAssertEqual(app.textViews.count, 1)
        XCTAssertTrue((text.value as? String ?? "").contains("retrieval-first"))
        XCTAssertTrue(app.staticTexts["reader.title"].exists)
    }

    private func launchReader(extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--lexical-ui-tests", "--lexical-e2e-reset-state",
            "--lexical-e2e-complete-onboarding", "--lexical-e2e-free-limit"
        ] + extraArguments
        app.launch()
        let card = app.otherElements.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "reading.article.")
        ).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        card.tap()
        XCTAssertTrue(app.staticTexts["reader.title"].waitForExistence(timeout: 15))
        return app
    }
}
