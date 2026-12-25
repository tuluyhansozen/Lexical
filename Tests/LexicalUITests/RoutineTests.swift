import XCTest

/// Uses the app like a learner does, on several days with a restart in between.
@MainActor
final class RoutineTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testDailyRoutineAcrossSkippedDays() {
        launch(day: 0, resetsStore: true)
        finishLevelCheck()
        takeScreenshot("New word")
        learnFiveWords(takesScreenshots: true)
        XCTAssertTrue(app.staticTexts["That's it for today"].waitForExistence(timeout: 5))
        takeScreenshot("Finish")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.staticTexts["Done for today"].waitForExistence(timeout: 5))

        launch(day: 1)
        takeScreenshot("Today")
        app.buttons["Start"].tap()
        reviewWords(count: 5, takesScreenshots: true)
        learnFiveWords()
        app.buttons["Done"].tap()

        // After four missed weeks all ten words are due.
        launch(day: 30)
        app.buttons["Start"].tap()
        reviewWords(count: 10)
        learnFiveWords()
        app.buttons["Done"].tap()

        app.buttons["My Words"].tap()
        XCTAssertTrue(app.buttons["Show, Learning (15)"].firstMatch.exists || app.staticTexts["Learning (15)"].exists)
        takeScreenshot("My words")
        app.buttons["Progress"].tap()
        XCTAssertTrue(app.staticTexts["15, Learning"].waitForExistence(timeout: 5))
        takeScreenshot("Progress")
    }

    func testTypingAWordAfterALongGap() {
        launch(day: 0, resetsStore: true)
        finishLevelCheck()
        learnFiveWords()

        for day in [1, 20] {
            launch(day: day)
            app.buttons["Start"].tap()
            for _ in 1...5 {
                XCTAssertTrue(app.buttons["Show Word"].waitForExistence(timeout: 5))
                app.buttons["Show Word"].tap()
                app.buttons["rating-Easy"].tap()
            }
        }

        launch(day: 500)
        app.buttons["Start"].tap()
        let field = app.textFields["Type the word"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        // Letters that are typed before the keyboard is up get lost.
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("wrong")
        XCTAssertEqual(field.value as? String, "wrong")
        takeScreenshot("Typing")
        app.buttons["Check"].tap()
        XCTAssertTrue(app.staticTexts["This one comes back in a moment"].waitForExistence(timeout: 5))
        takeScreenshot("Typing result")
        app.buttons["Continue"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 5))
    }

    func testLargestTextSizeKeepsEveryButtonInReach() {
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        launch(day: 0, resetsStore: true)
        finishLevelCheck()
        XCTAssertTrue(app.buttons["Learn This Word"].isHittable)
        XCTAssertTrue(app.buttons["Skip"].isHittable)
        takeScreenshot("Largest text")
        app.buttons["Learn This Word"].tap()
        app.buttons["Enough new words for today"].tap()
        takeScreenshot("Largest text, front")
        app.buttons["Show Word"].tap()
        XCTAssertTrue(app.buttons["Got It"].isHittable)
        takeScreenshot("Largest text, back", delay: 0.6)
    }

    func testRemovingAWordAndDeletingData() {
        launch(day: 0, resetsStore: true)
        finishLevelCheck()
        app.buttons["Learn This Word"].tap()
        app.buttons["Close"].tap()

        app.buttons["My Words"].tap()
        app.buttons["my-word"].firstMatch.tap()
        app.buttons["Remove from My Words"].tap()
        app.buttons["Remove"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Learn This Word"].waitForExistence(timeout: 5))
        takeScreenshot("Word")

        app.buttons["Today"].tap()
        app.buttons["Settings"].tap()
        takeScreenshot("Settings")
        app.buttons["Delete My Data"].tap()
        app.buttons["Delete Everything"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Find My Level"].waitForExistence(timeout: 5))
    }

    // MARK: - Steps

    private func launch(day: Int, resetsStore: Bool = false) {
        app.terminate()
        let arguments = app.launchArguments.prefix { $0 != "-testStore" }
        app.launchArguments = arguments + [
            "-testStore", name.filter(\.isLetter),
            "-dayOffset", String(day),
            "-resetStore", resetsStore ? "YES" : "NO"
        ]
        app.launch()
    }

    private func finishLevelCheck() {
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

    private func learnFiveWords(takesScreenshots: Bool = false) {
        for _ in 1...5 {
            XCTAssertTrue(app.buttons["Learn This Word"].waitForExistence(timeout: 5))
            app.buttons["Learn This Word"].tap()
        }
        for recall in 1...10 {
            XCTAssertTrue(app.buttons["Show Word"].waitForExistence(timeout: 5))
            if recall == 1, takesScreenshots { takeScreenshot("Practice") }
            app.buttons["Show Word"].tap()
            if recall == 1, takesScreenshots { takeScreenshot("Practice back", delay: 0.6) }
            app.buttons["Got It"].tap()
        }
    }

    /// Forgets the first word, which has to come back at the end.
    private func reviewWords(count: Int, takesScreenshots: Bool = false) {
        for index in 1...count {
            XCTAssertTrue(app.buttons["Show Word"].waitForExistence(timeout: 5))
            XCTAssertFalse(app.buttons["Listen"].exists, "The front must not give the word away")
            if index == 1, takesScreenshots { takeScreenshot("Review front") }
            if index == 2 {
                tapCard()
                XCTAssertTrue(app.buttons["rating-Good"].waitForExistence(timeout: 5))
                tapCard()
                XCTAssertTrue(app.buttons["Show Word"].waitForExistence(timeout: 5))
                XCTAssertFalse(app.buttons["rating-Good"].exists, "The front must not show the answers")
                tapCard()
            } else {
                app.buttons["Show Word"].tap()
            }
            if index == 1, takesScreenshots { takeScreenshot("Review", delay: 0.6) }
            app.buttons[index == 1 ? "rating-Forgot" : "rating-Good"].tap()
        }
        app.buttons["Show Word"].tap()
        app.buttons["Got It"].tap()
    }

    /// Taps below the card's text, where nothing else reacts to a tap.
    private func tapCard() {
        let card = app.descendants(matching: .any)["flip-card"].firstMatch
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
    }

    /// Waits for `delay` seconds first, for example until a card has turned over.
    private func takeScreenshot(_ name: String, delay: TimeInterval = 0) {
        Thread.sleep(forTimeInterval: delay)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
