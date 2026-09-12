import XCTest

final class ExploreUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testMissingDataShowsNonActionableEmptyState() {
        let app = XCUIApplication()
        app.launchArguments = [
            "--lexical-ui-tests", "--lexical-e2e-reset-state",
            "--lexical-e2e-complete-onboarding", "--lexical-debug-open-explore"
        ]
        app.launch()

        XCTAssertTrue(app.staticTexts["explore.headerTitle"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.otherElements["explore.emptyState"].waitForExistence(timeout: 10)
            || app.staticTexts["No word family today"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["explore.node.root"].exists, "no Figma sample words as buttons")
        XCTAssertFalse(app.buttons["explore.node.leaf.0"].exists)
    }

    func testOnlyRealFamilyMembersAreLeavesAndRootIsNotActionable() {
        let app = XCUIApplication()
        app.launchArguments = [
            "--lexical-ui-tests", "--lexical-e2e-reset-state", "--lexical-e2e-complete-onboarding",
            "--lexical-e2e-explore-fixture", "--lexical-debug-open-explore"
        ]
        app.launch()

        let root = app.buttons["explore.node.root"]
        XCTAssertTrue(root.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["explore.node.leaf.2"].exists, "three fixture members")
        XCTAssertFalse(app.buttons["explore.node.leaf.3"].exists, "empty slots are absent")

        root.tap()
        XCTAssertTrue(app.staticTexts["wordinfo.title"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["wordinfo.addToDeckButton"].exists, "a root cannot be added as a card")
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(root.waitForExistence(timeout: 5))

        app.buttons["explore.node.leaf.0"].tap()
        XCTAssertTrue(app.buttons["wordinfo.addToDeckButton"].waitForExistence(timeout: 10), "members remain actionable")
    }
}
