import XCTest

/// Starts the app on a chosen day with its own progress, and leads it through
/// the steps that several tests share.
@MainActor
class AppTestCase: XCTestCase {
    let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// With no value for `isPremium`, the app asks the App Store.
    func launch(day: Int, resetsStore: Bool = false, isPremium: Bool? = false, isSignedIn: Bool = false, usesLargestText: Bool = false) {
        app.terminate()
        app.launchArguments = [
            "-testStore", name.filter(\.isLetter),
            "-dayOffset", String(day),
            "-resetStore", resetsStore ? "YES" : "NO",
            "-signedIn", isSignedIn ? "YES" : "NO"
        ]
        if let isPremium { app.launchArguments += ["-premium", isPremium ? "YES" : "NO"] }
        if usesLargestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
    }

    /// Finds the level and chooses three interests.
    func finishOnboarding() {
        XCTAssertTrue(app.buttons["Find My Level"].waitForExistence(timeout: 20))
        takeScreenshot("Welcome")
        app.buttons["Find My Level"].tap()
        for question in 1...16 {
            if question == 2 { takeScreenshot("Level check") }
            app.buttons["No"].tap()
        }
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 5))
        takeScreenshot("Level result")
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["Choose 3 More"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Choose 3 More"].isEnabled)
        for interest in ["Travel", "Food", "Nature"] {
            scroll(to: interest, above: 0.7)
            tap(interest)
        }
        takeScreenshot("Interests")
        tap("Continue")
        XCTAssertTrue(app.buttons["Learn This Word"].waitForExistence(timeout: 5))
    }

    func learnFiveWords(takesScreenshots: Bool = false) {
        for _ in 1...5 {
            tap("Learn This Word")
        }
        for recall in 1...10 {
            XCTAssertTrue(app.buttons["Show Word"].waitForExistence(timeout: 5))
            if recall == 1, takesScreenshots { takeScreenshot("Practice") }
            tap("Show Word")
            if recall == 1, takesScreenshots { takeScreenshot("Practice back", delay: 0.6) }
            tap("Got It")
        }
    }

    /// Waits for the button first, because some appear after an animation.
    func tap(_ button: String, timeout: TimeInterval = 5) {
        XCTAssertTrue(app.buttons[button].firstMatch.waitForExistence(timeout: timeout), "No button “\(button)”")
        app.buttons[button].firstMatch.tap()
    }

    /// Scrolls down until the button can be tapped and its center is above this
    /// part of the screen's height. A button bar at the bottom covers what is below.
    func scroll(to button: String, above limit: Double = 1) {
        let button = app.buttons[button].firstMatch
        for _ in 1...8 where !button.isHittable || button.frame.midY > app.frame.height * limit {
            app.swipeUp(velocity: .slow)
        }
    }

    /// Waits for `delay` seconds first, for example until a card has turned over.
    func takeScreenshot(_ name: String, delay: TimeInterval = 0) {
        Thread.sleep(forTimeInterval: delay)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
