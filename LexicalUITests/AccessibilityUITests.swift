import XCTest

/// Primary actions stay reachable (by scrolling when needed) and at least
/// 44pt on each side at the largest accessibility text size. Reduce Motion
/// has no simulator launch switch, so that path lives in MotionTokenTests.
final class AccessibilityUITests: XCTestCase {
    private let largestText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testPromptActionsStayHittableAtLargestTextSize() {
        let app = launch(arguments: ["--lexical-e2e-reset-state", "--lexical-e2e-complete-onboarding", "--lexical-e2e-pending-prompt"])
        XCTAssertTrue(app.staticTexts["prompt.title"].waitForExistence(timeout: 15))
        assertTouchTarget(app.buttons["prompt.checkButton"], "Check", in: app)
        assertTouchTarget(app.buttons["prompt.revealButton"], "Reveal answer", in: app)
        app.buttons["prompt.revealButton"].tap()
        XCTAssertTrue(app.buttons["prompt.gradeGood"].waitForExistence(timeout: 10), "reveal exposes the grade buttons")
        for grade in ["prompt.gradeAgain", "prompt.gradeHard", "prompt.gradeGood", "prompt.gradeEasy"] {
            assertTouchTarget(app.buttons[grade], grade, in: app)
        }
    }

    func testTabsAndSettingsStayHittableAtLargestTextSize() {
        let app = launch(arguments: ["--lexical-e2e-reset-state", "--lexical-e2e-complete-onboarding"])
        XCTAssertTrue(app.buttons["tab.learn"].waitForExistence(timeout: 15))
        for tab in ["tab.learn", "tab.explore", "tab.review", "tab.stats", "tab.profile"] {
            assertTouchTarget(app.buttons[tab], tab, in: app)
        }
        app.buttons["tab.profile"].tap()
        // A system switch is 31pt tall by design; its row is the hit target.
        let toggle = app.switches["settings.notificationsToggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        scrollUntilHittable(toggle, in: app)
        XCTAssertTrue(toggle.isHittable, "notification toggle stays reachable")
    }

    func testOnboardingActionsStayHittableAtLargestTextSize() {
        let app = launch(arguments: ["--lexical-e2e-reset-state", "--lexical-e2e-show-onboarding"])
        let primary = app.buttons["onboarding.primaryButton"]
        XCTAssertTrue(primary.waitForExistence(timeout: 15))
        assertTouchTarget(primary, "Get Started", in: app)
        primary.tap()
        let good = app.buttons["onboarding.fsrsGoodButton"]
        XCTAssertTrue(good.waitForExistence(timeout: 10))
        assertTouchTarget(good, "Good", in: app)

        let interests = launch(arguments: ["--lexical-e2e-reset-state", "--lexical-e2e-onboarding-interests-step"])
        XCTAssertTrue(interests.staticTexts["onboarding.interestsHeadline"].waitForExistence(timeout: 15))
        assertTouchTarget(interests.buttons["onboarding.skipButton"], "Skip", in: interests)
        let chip = interests.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'onboarding.interest.'")).firstMatch
        XCTAssertTrue(chip.waitForExistence(timeout: 10))
        assertTouchTarget(chip, "interest chip", in: interests)
    }

    /// Double-length pseudolanguage stands in for long translations: every
    /// localized string renders twice, so layouts must wrap rather than clip.
    func testPseudolanguageKeepsPrimaryActionsReachableAtNormalAndLargestSizes() {
        for textSize in [[], largestText] {
            let app = XCUIApplication()
            app.launchArguments = [
                "--lexical-ui-tests", "--lexical-e2e-reset-state", "--lexical-e2e-complete-onboarding",
                "--lexical-e2e-pending-prompt", "-NSDoubleLocalizedStrings", "YES"
            ] + textSize
            app.launch()
            XCTAssertTrue(app.staticTexts["prompt.title"].waitForExistence(timeout: 15))
            let check = app.buttons["prompt.checkButton"]
            assertTouchTarget(check, "Check", in: app)
            XCTAssertEqual(check.label, "Check Check", "the pseudolanguage is active")
            assertTouchTarget(app.buttons["prompt.revealButton"], "Reveal answer", in: app)

            app.buttons["prompt.closeButton"].tap()
            XCTAssertTrue(app.buttons["tab.learn"].waitForExistence(timeout: 10))
            for tab in ["tab.learn", "tab.explore", "tab.review", "tab.stats", "tab.profile"] {
                assertTouchTarget(app.buttons[tab], tab, in: app)
            }
        }
    }

    private func scrollUntilHittable(_ element: XCUIElement, in app: XCUIApplication) {
        var attempts = 0
        while !element.isHittable, attempts < 6 {
            app.swipeUp()
            attempts += 1
            // Kept only when the test fails, to show where scrolling left the screen.
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "after swipe \(attempts)"
            add(shot)
        }
    }

    private func assertTouchTarget(_ element: XCUIElement, _ label: String, in app: XCUIApplication,
                                   file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(label) exists", file: file, line: line)
        scrollUntilHittable(element, in: app)
        XCTAssertTrue(element.isHittable, "\(label) is hittable", file: file, line: line)
        XCTAssertGreaterThanOrEqual(element.frame.height, 44, "\(label) height \(element.frame.height)", file: file, line: line)
        XCTAssertGreaterThanOrEqual(element.frame.width, 44, "\(label) width \(element.frame.width)", file: file, line: line)
    }

    private func launch(arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--lexical-ui-tests"] + arguments + largestText
        app.launch()
        return app
    }
}
