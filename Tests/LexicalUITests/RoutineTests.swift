import XCTest

/// Uses the app like a learner does, on several days with a restart in between.
final class RoutineTests: AppTestCase {
    func testDailyRoutineAcrossSkippedDays() {
        launch(day: 0, resetsStore: true)
        finishLevelCheck()
        takeScreenshot("New word")
        learnFiveWords(takesScreenshots: true)
        XCTAssertTrue(app.staticTexts["That's it for today"].waitForExistence(timeout: 5))
        takeScreenshot("Finish")
        tap("Done")
        XCTAssertTrue(app.staticTexts["Done for today"].waitForExistence(timeout: 5))

        launch(day: 1)
        takeScreenshot("Today")
        tap("Start")
        reviewWords(count: 5, takesScreenshots: true)
        learnFiveWords()
        tap("Done")

        // After four missed weeks all ten words are due.
        launch(day: 30)
        tap("Start")
        reviewWords(count: 10)
        learnFiveWords()
        tap("Done")

        tap("My Words")
        XCTAssertTrue(app.buttons["Show, Learning (15)"].firstMatch.exists || app.staticTexts["Learning (15)"].exists)
        takeScreenshot("My words")
        tap("Progress")
        XCTAssertTrue(app.staticTexts["15, Learning"].waitForExistence(timeout: 5))
        takeScreenshot("Progress")
    }

    func testTypingAWordAfterALongGap() {
        launch(day: 0, resetsStore: true)
        finishLevelCheck()
        learnFiveWords()

        for day in [1, 20] {
            launch(day: day)
            tap("Start")
            for _ in 1...5 {
                tap("Show Word")
                tap("rating-Easy")
            }
        }

        launch(day: 500)
        tap("Start")
        let field = app.textFields["Type the word"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        // Letters that are typed before the keyboard is up get lost.
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("wrong")
        XCTAssertEqual(field.value as? String, "wrong")
        takeScreenshot("Typing")
        tap("Check")
        XCTAssertTrue(app.staticTexts["This one comes back in a moment"].waitForExistence(timeout: 5))
        takeScreenshot("Typing result")
        tap("Continue")
        XCTAssertTrue(field.waitForExistence(timeout: 5))
    }

    func testLargestTextSizeKeepsEveryButtonInReach() {
        launch(day: 0, resetsStore: true, usesLargestText: true)
        finishLevelCheck()
        XCTAssertTrue(app.buttons["Learn This Word"].isHittable)
        XCTAssertTrue(app.buttons["Skip"].isHittable)
        takeScreenshot("Largest text")
        tap("Learn This Word")
        tap("Enough new words for today")
        takeScreenshot("Largest text, front")
        tap("Show Word")
        XCTAssertTrue(app.buttons["Got It"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Got It"].isHittable)
        takeScreenshot("Largest text, back", delay: 0.6)
    }

    func testRemovingAWordAndDeletingData() {
        launch(day: 0, resetsStore: true)
        finishLevelCheck()
        tap("Learn This Word")
        tap("Close")

        tap("My Words")
        tap("word-row")
        tap("Remove from My Words")
        tap("Remove")
        XCTAssertTrue(app.buttons["Learn This Word"].waitForExistence(timeout: 5))
        takeScreenshot("Word")

        tap("Today")
        tap("Settings")
        takeScreenshot("Settings")
        app.swipeUp()
        tap("Delete My Data")
        tap("Delete Everything")
        XCTAssertTrue(app.buttons["Find My Level"].waitForExistence(timeout: 5))
    }

    // MARK: - Steps

    private func learnFiveWords(takesScreenshots: Bool = false) {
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
                tap("Show Word")
            }
            if index == 1, takesScreenshots { takeScreenshot("Review", delay: 0.6) }
            tap(index == 1 ? "rating-Forgot" : "rating-Good")
        }
        tap("Show Word")
        tap("Got It")
    }

    /// Taps below the card's text, where nothing else reacts to a tap.
    private func tapCard() {
        let card = app.descendants(matching: .any)["flip-card"].firstMatch
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
    }
}
