import XCTest

final class LexicalUITests: XCTestCase {
    func testReadingDeepLinksOpenExactArticleAndRecoverFromMissingID() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "--lexical-ui-tests", "--lexical-e2e-reset-state",
            "--lexical-e2e-complete-onboarding", "--lexical-e2e-free-limit"
        ]
        app.launch()
        let card = app.otherElements.matching(
            NSPredicate(format: "identifier BEGINSWITH %@", "reading.article.")
        ).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 15))
        let id = String(card.identifier.dropFirst("reading.article.".count))
        XCTAssertNotNil(UUID(uuidString: id))
        // XCUIApplication.open relaunches the app with the URL delivered directly
        // (no Springboard confirmation). Do not regenerate the fixture ID.
        app.launchArguments = ["--lexical-ui-tests", "--lexical-e2e-complete-onboarding"]
        app.open(try XCTUnwrap(URL(string: "lexical://article?id=\(id)")))
        let title = app.staticTexts["reader.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        XCTAssertEqual(title.label, "The Future of Urban Farming")

        app.open(try XCTUnwrap(URL(string: "lexical://article?id=00000000-0000-0000-0000-000000000010")))
        let recovery = app.buttons["Return to Reading"]
        XCTAssertTrue(recovery.waitForExistence(timeout: 10))
        recovery.tap()
        XCTAssertTrue(card.waitForExistence(timeout: 10))
    }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    /// Premium readers get the newest article plus a Recent history; the free
    /// tier lists stored articles without it.
    func testFreeAndPremiumTiersShapeTheReadingFeed() {
        let base = ["--lexical-ui-tests", "--lexical-e2e-reset-state", "--lexical-e2e-complete-onboarding"]
        let cards = NSPredicate(format: "identifier BEGINSWITH %@", "reading.article.")

        let free = XCUIApplication()
        free.launchArguments = base + ["--lexical-e2e-free-limit"]
        free.launch()
        XCTAssertTrue(free.staticTexts["reading.headerTitle"].waitForExistence(timeout: 15))
        XCTAssertTrue(free.descendants(matching: .any).matching(cards).firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(free.descendants(matching: .any)["reading.recent"].exists, "the free feed has no Recent history")

        let premium = XCUIApplication()
        premium.launchArguments = base + ["--lexical-e2e-premium"]
        premium.launch()
        XCTAssertTrue(premium.staticTexts["reading.headerTitle"].waitForExistence(timeout: 15))
        XCTAssertTrue(premium.descendants(matching: .any)["reading.recent"].waitForExistence(timeout: 10))
    }

    func testAppLaunches() {
        let app = XCUIApplication()
        app.launchArguments = [
            "--lexical-ui-tests",
            "--lexical-e2e-no-bootstrap"
        ]
        app.launch()

        XCTAssertTrue(
            app.wait(for: .runningForeground, timeout: 10),
            "Lexical should reach the foreground during the UI smoke test."
        )
    }
}
