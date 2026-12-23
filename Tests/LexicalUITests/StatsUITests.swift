import XCTest

final class StatsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testEmptyHistoryShowsCTAThatRoutesToPractice() {
        let app = launch(arguments: ["--lexical-e2e-reset-state", "--lexical-e2e-complete-onboarding", "--lexical-debug-open-stats"])
        XCTAssertTrue(app.staticTexts["stats.title"].waitForExistence(timeout: 15))
        let cta = app.buttons["stats.emptyCTA"]
        XCTAssertTrue(cta.waitForExistence(timeout: 10), "a genuinely empty history shows the call to action")
        XCTAssertFalse(app.otherElements["stats.errorCard"].exists)
        cta.tap()
        XCTAssertTrue(app.staticTexts["review.headerTitle"].waitForExistence(timeout: 10), "the CTA opens Practice")
    }

    func testSeededHistoryShowsMetricsWithoutTheEmptyCTA() {
        let app = launch(arguments: [
            "--lexical-e2e-reset-state", "--lexical-e2e-complete-onboarding",
            "--lexical-e2e-scenario-regular-2words-day28-articles4", "--lexical-debug-open-stats"
        ])
        XCTAssertTrue(app.staticTexts["stats.title"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["stats.period.week"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["stats.emptyCTA"].waitForExistence(timeout: 3), "real activity never shows the empty CTA")
        XCTAssertFalse(app.otherElements["stats.loading"].exists)
        let acquired = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'acquired'")).firstMatch
        XCTAssertTrue(acquired.exists, "metric cards render")
    }

    func testAccessibilitySizeKeepsPeriodSelectionReachable() {
        let app = launch(arguments: [
            "--lexical-e2e-reset-state", "--lexical-e2e-complete-onboarding", "--lexical-debug-open-stats",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"
        ])
        XCTAssertTrue(app.staticTexts["stats.title"].waitForExistence(timeout: 15))
        let week = app.buttons["stats.period.week"]
        XCTAssertTrue(week.waitForExistence(timeout: 10))
        XCTAssertTrue(week.isHittable, "period selection stays reachable without truncation")
        XCTAssertTrue(app.buttons["stats.period.month"].exists)
    }

    private func launch(arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--lexical-ui-tests"] + arguments
        app.launch()
        return app
    }
}
