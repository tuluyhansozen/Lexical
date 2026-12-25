import XCTest

/// Getting an article, reading it and checking its words.
final class ArticleTests: AppTestCase {
    func testReadingTheFirstArticles() {
        launch(day: 0, resetsStore: true, isSignedIn: true)
        finishOnboarding()
        tap("Close")
        tap("Read")
        XCTAssertFalse(app.buttons["Write My Article"].exists)
        takeScreenshot("Read, no words yet", delay: 0.5)
        tap("Today")
        tap("Start")
        learnFiveWords()
        tap("Done")

        tap("Read")
        tap("Write My Article")
        tap("newest-article")
        XCTAssertTrue(app.buttons["Report"].waitForExistence(timeout: 5))
        takeScreenshot("Article", delay: 0.5)

        // One of the learner's words asks for its meaning first.
        let title = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'A story with '")).firstMatch.label
        let word = app.links[String(title.dropFirst("A story with ".count))].firstMatch
        XCTAssertTrue(word.waitForExistence(timeout: 5), app.debugDescription)
        word.tap()
        XCTAssertTrue(app.buttons["meaning-choice"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "meaning-choice").count, 3)
        takeScreenshot("Meaning question", delay: 0.5)
        tap("meaning-choice")
        XCTAssertTrue(app.staticTexts["What does it mean?"].waitForNonExistence(timeout: 5))
        takeScreenshot("Meaning answer", delay: 0.5)
        tap("Close")

        for _ in 1...5 where !app.buttons["Check My Words"].isHittable { app.swipeUp() }
        takeScreenshot("Article, end", delay: 0.5)
        tap("Check My Words")
        for card in 1...5 {
            tap("Show Word")
            if card == 1 { takeScreenshot("Check", delay: 0.5) }
            tap("Got It")
        }
        XCTAssertTrue(app.staticTexts["You remembered 5 of 5 words"].waitForExistence(timeout: 5))
        takeScreenshot("Check, result", delay: 0.5)
        tap("Done")
        XCTAssertTrue(app.staticTexts["You've checked these words"].waitForExistence(timeout: 5))

        // The next article comes a week later and locks the first one.
        launch(day: 3, isSignedIn: true)
        tap("Read", timeout: 20)
        XCTAssertTrue(app.buttons["newest-article"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Write My Article"].exists)
        takeScreenshot("Read, waiting", delay: 0.5)
        launch(day: 7, isSignedIn: true)
        tap("Read", timeout: 20)
        tap("Write My Article")
        XCTAssertTrue(app.buttons["locked-article"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["open-article"].exists)
        takeScreenshot("Read, two articles", delay: 0.5)

        // With Premium the first one opens too, and the check counts as a review.
        launch(day: 7, isPremium: true, isSignedIn: true)
        tap("Read", timeout: 20)
        XCTAssertTrue(app.buttons["open-article"].waitForExistence(timeout: 5))
        tap("newest-article")
        for _ in 1...5 where !app.buttons["Check My Words"].isHittable { app.swipeUp() }
        tap("Check My Words")
        tap("Show Word")
        tap("rating-Good")
    }

    func testPermissionComesBeforeSigningIn() {
        launch(day: 0, resetsStore: true)
        finishOnboarding()
        learnFiveWords()
        tap("Done")
        tap("Read")
        tap("Write My Article")
        XCTAssertTrue(app.buttons["Allow"].waitForExistence(timeout: 5))
        takeScreenshot("Permission", delay: 0.5)
        tap("Allow")
        XCTAssertTrue(app.buttons["Not Now"].waitForExistence(timeout: 5))
        takeScreenshot("Sign in", delay: 1)
        tap("Not Now")
        XCTAssertTrue(app.buttons["Write My Article"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["newest-article"].exists)
    }

    func testChangingInterestsAndDeletingTheAccount() {
        launch(day: 0, resetsStore: true, isSignedIn: true)
        finishOnboarding()
        tap("Close")
        tap("Settings")
        scroll(to: "Interests")
        tap("Interests")
        XCTAssertTrue(app.buttons["Food"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Food"].isSelected)
        tap("Space")
        tap("Food")
        takeScreenshot("Settings, interests", delay: 0.5)
        app.navigationBars.buttons.firstMatch.tap()
        tap("Interests")
        XCTAssertTrue(app.buttons["Space"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Space"].isSelected)
        XCTAssertFalse(app.buttons["Food"].isSelected)
        app.navigationBars.buttons.firstMatch.tap()

        scroll(to: "Delete Account")
        takeScreenshot("Settings, account", delay: 0.5)
        tap("Delete Account")
        takeScreenshot("Delete account", delay: 0.5)
        app.buttons.matching(NSPredicate(format: "label == 'Delete Account'")).allElementsBoundByIndex.last(where: \.isHittable)?.tap()
        XCTAssertTrue(app.buttons["Sign Out"].waitForNonExistence(timeout: 5))
    }

    func testLargestTextSize() {
        launch(day: 0, resetsStore: true, isSignedIn: true, usesLargestText: true)
        finishOnboarding()
        learnFiveWords()
        tap("Done")
        tap("Read")
        for _ in 1...5 where !app.buttons["Write My Article"].isHittable { app.swipeUp() }
        takeScreenshot("Largest text, Read", delay: 0.5)
        tap("Write My Article")
        tap("newest-article")
        XCTAssertTrue(app.buttons["Report"].waitForExistence(timeout: 5))
        takeScreenshot("Largest text, article", delay: 0.5)
    }
}
