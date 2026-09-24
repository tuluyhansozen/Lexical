import XCTest

final class OnboardingUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testSwipesCannotBypassWelcomeOrFSRSGates() {
        let app = XCUIApplication()
        app.launchArguments = ["--lexical-ui-tests", "--lexical-e2e-reset-state", "--lexical-e2e-show-onboarding"]
        app.launch()

        let welcome = app.staticTexts["onboarding.welcomeHeadline"]
        XCTAssertTrue(welcome.waitForExistence(timeout: 15))
        app.swipeLeft()
        app.swipeLeft()
        XCTAssertTrue(welcome.exists, "swiping must not leave Welcome")

        app.buttons["onboarding.primaryButton"].tap()
        let good = app.buttons["onboarding.fsrsGoodButton"]
        XCTAssertTrue(good.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["onboarding.primaryButton"].isEnabled, "FSRS requires tapping Good first")
        app.swipeLeft()
        app.swipeLeft()
        XCTAssertTrue(good.exists, "swiping must not leave FSRS before Good is tapped")
        XCTAssertFalse(app.staticTexts["onboarding.calibrationHeadline"].exists)
    }

    func testOptionalStepsSkipOnlyThroughVisibleSkipAction() {
        let app = XCUIApplication()
        app.launchArguments = ["--lexical-ui-tests", "--lexical-e2e-reset-state", "--lexical-e2e-onboarding-interests-step"]
        app.launch()

        let interests = app.staticTexts["onboarding.interestsHeadline"]
        XCTAssertTrue(interests.waitForExistence(timeout: 15))
        app.swipeLeft()
        XCTAssertTrue(interests.exists, "an optional step cannot be swiped past")
        XCTAssertFalse(app.buttons["onboarding.primaryButton"].isEnabled, "fewer than two interests cannot continue")

        let skip = app.buttons["onboarding.skipButton"]
        XCTAssertTrue(skip.exists)
        skip.tap()
        XCTAssertTrue(app.staticTexts["onboarding.articleStyleHeadline"].waitForExistence(timeout: 10))
    }

    func testPremiumStepContinuesOnTheFreePlan() {
        let app = XCUIApplication()
        app.launchArguments = ["--lexical-ui-tests", "--lexical-e2e-reset-state", "--lexical-e2e-onboarding-premium-step"]
        app.launch()

        XCTAssertTrue(app.staticTexts["onboarding.premiumHeadline"].waitForExistence(timeout: 15))
        let continueFree = app.buttons["onboarding.continueFreeButton"]
        XCTAssertTrue(continueFree.waitForExistence(timeout: 10))
        XCTAssertEqual(continueFree.label, "Continue with Free")
        continueFree.tap()
        XCTAssertTrue(app.staticTexts["onboarding.completionHeadline"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.buttons["onboarding.primaryButton"].label, "Start Learning")
    }

    func testReplayOnboardingRequiresConfirmationAndCanBeCancelled() {
        let app = XCUIApplication()
        app.launchArguments = ["--lexical-ui-tests", "--lexical-e2e-reset-state", "--lexical-e2e-complete-onboarding"]
        app.launch()
        app.buttons["tab.profile"].tap()

        let accountMenu = app.buttons["settings.accountMenu"]
        XCTAssertTrue(accountMenu.waitForExistence(timeout: 10))
        app.swipeUp()
        accountMenu.tap()
        app.buttons["Replay Onboarding"].tap()
        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5), "replay must ask for confirmation")
        cancel.tap()
        XCTAssertTrue(app.buttons["tab.profile"].waitForExistence(timeout: 5), "cancel keeps the learner in the app")
        XCTAssertFalse(app.staticTexts["onboarding.title"].exists)

        accountMenu.tap()
        app.buttons["Replay Onboarding"].tap()
        let confirm = app.buttons["Replay"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.staticTexts["onboarding.welcomeHeadline"].waitForExistence(timeout: 10))
    }
}
