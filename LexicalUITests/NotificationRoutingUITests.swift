import XCTest

final class NotificationRoutingUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testDeniedAuthorizationShowsRecoveryAndKeepsToggleOff() {
        let app = XCUIApplication()
        app.launchArguments = [
            "--lexical-ui-tests", "--lexical-e2e-reset-state",
            "--lexical-e2e-complete-onboarding", "--lexical-e2e-notifications-denied"
        ]
        app.launch()
        app.buttons["tab.profile"].tap()

        XCTAssertTrue(app.staticTexts["settings.notificationsDenied"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["settings.openSystemSettings"].exists)
        let toggle = app.switches["settings.notificationsToggle"]
        XCTAssertTrue(toggle.exists)
        XCTAssertEqual(toggle.value as? String, "Off", "a denied system permission must not look enabled")
    }

    func testStagedPromptRouteOpensOnceAndDoesNotReplayAfterRelaunch() {
        let app = XCUIApplication()
        app.launchArguments = [
            "--lexical-ui-tests", "--lexical-e2e-reset-state",
            "--lexical-e2e-complete-onboarding", "--lexical-e2e-pending-prompt"
        ]
        app.launch()
        let close = app.buttons["prompt.closeButton"]
        XCTAssertTrue(close.waitForExistence(timeout: 15), "a staged prompt route must open the prompt card")
        close.tap()
        XCTAssertFalse(close.waitForExistence(timeout: 2))

        app.launchArguments = ["--lexical-ui-tests", "--lexical-e2e-complete-onboarding"]
        app.launch()
        XCTAssertTrue(app.buttons["tab.learn"].waitForExistence(timeout: 15))
        XCTAssertFalse(close.waitForExistence(timeout: 3), "a consumed route must never replay")
    }
}
