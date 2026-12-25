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
    func launch(day: Int, resetsStore: Bool = false, isPremium: Bool? = false, usesLargestText: Bool = false) {
        app.terminate()
        app.launchArguments = [
            "-testStore", name.filter(\.isLetter),
            "-dayOffset", String(day),
            "-resetStore", resetsStore ? "YES" : "NO"
        ]
        if let isPremium { app.launchArguments += ["-premium", isPremium ? "YES" : "NO"] }
        if usesLargestText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launch()
    }

    func finishLevelCheck() {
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
        XCTAssertTrue(app.buttons["Learn This Word"].waitForExistence(timeout: 5))
    }

    /// Waits for the button first, because some appear after an animation.
    func tap(_ button: String, timeout: TimeInterval = 5) {
        XCTAssertTrue(app.buttons[button].firstMatch.waitForExistence(timeout: timeout), "No button “\(button)”")
        app.buttons[button].firstMatch.tap()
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
