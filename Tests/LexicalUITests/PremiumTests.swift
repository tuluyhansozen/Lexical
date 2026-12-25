@preconcurrency import StoreKitTest
import XCTest

/// Explore and Premium, as a free learner and as a subscriber.
final class PremiumTests: AppTestCase {
    func testFreeLearnerOpensOneFamily() {
        launch(day: 0, resetsStore: true, isPremium: false)
        finishLevelCheck()
        tap("Close")
        tap("Explore")
        XCTAssertTrue(app.buttons["open-family"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "open-family").count, 1)
        XCTAssertTrue(app.buttons["locked-family"].firstMatch.exists)
        takeScreenshot("Explore")

        tap("open-family")
        XCTAssertTrue(app.buttons["word-row"].firstMatch.waitForExistence(timeout: 5))
        takeScreenshot("Family", delay: 0.5)
        tap("word-row")
        tap("Learn This Word")
        XCTAssertTrue(app.buttons["Remove from My Words"].waitForExistence(timeout: 5))

        // A second word of the same family has to wait until tomorrow.
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["word-row"].firstMatch.waitForExistence(timeout: 5))
        app.buttons.matching(identifier: "word-row").element(boundBy: 1).tap()
        XCTAssertTrue(app.buttons["Learn This Word"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Learn This Word"].isEnabled)
        takeScreenshot("Second word", delay: 0.5)

        launch(day: 7)
        tap("Explore")
        takeScreenshot("Explore, second week", delay: 0.5)
    }

    func testPremiumLearnerOpensEveryFamilyAndChoosesTwentyWords() {
        launch(day: 0, resetsStore: true, isPremium: true)
        finishLevelCheck()
        tap("Close")
        tap("Explore")
        XCTAssertTrue(app.buttons["open-family"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(app.buttons.matching(identifier: "open-family").count, 1)
        XCTAssertFalse(app.buttons["locked-family"].exists)
        takeScreenshot("Explore, Premium")

        tap("Today")
        XCTAssertTrue(app.staticTexts["10, new"].waitForExistence(timeout: 5))
        tap("Settings")
        takeScreenshot("Settings, Premium", delay: 0.5)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'New words per day'")).firstMatch.tap()
        let twenty = app.buttons.matching(NSPredicate(format: "label BEGINSWITH '20 words'")).firstMatch
        XCTAssertTrue(twenty.waitForExistence(timeout: 5))
        twenty.tap()
        XCTAssertTrue(twenty.isSelected)
        takeScreenshot("New words per day")

        // The choice is kept, but only counts while Premium lasts.
        launch(day: 0, isPremium: true)
        XCTAssertTrue(app.staticTexts["20, new"].waitForExistence(timeout: 20))
        launch(day: 0, isPremium: false)
        XCTAssertTrue(app.staticTexts["5, new"].waitForExistence(timeout: 20))
    }

    func testBuyingPremiumOpensEveryFamily() throws {
        let store = try SKTestSession(contentsOf: Self.storeURL)
        store.resetToDefaultState()
        store.clearTransactions()
        store.disableDialogs = true

        launch(day: 0, resetsStore: true)
        finishLevelCheck()
        tap("Close")
        tap("Explore")
        tap("locked-family")
        let yearly = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Yearly'")).firstMatch
        XCTAssertTrue(yearly.waitForExistence(timeout: 20), "The plans didn't load")
        takeScreenshot("Premium offer", delay: 1)
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Subscribe' OR label BEGINSWITH 'Try'")).firstMatch.tap()

        XCTAssertTrue(app.buttons["open-family"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["locked-family"].waitForNonExistence(timeout: 20))
        takeScreenshot("Explore after buying")
    }

    func testLargestTextSizeOnTheNewScreens() {
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        launch(day: 0, resetsStore: true, isPremium: false)
        finishLevelCheck()
        tap("Close")
        tap("Explore")
        takeScreenshot("Largest text, Explore", delay: 0.5)
        tap("open-family")
        takeScreenshot("Largest text, family", delay: 0.5)
        tap("Today")
        tap("Settings")
        takeScreenshot("Largest text, Settings", delay: 0.5)
    }

    private static let storeURL = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Config/Premium.storekit")
}
