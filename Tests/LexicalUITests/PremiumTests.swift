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
        let firstFamily = app.buttons["open-family"].firstMatch.label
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

        // A week later another family is open, and still only one.
        launch(day: 7, isPremium: false)
        XCTAssertTrue(app.buttons["Explore"].waitForExistence(timeout: 20))
        tap("Explore")
        let family = app.buttons["open-family"].firstMatch
        XCTAssertTrue(family.waitForExistence(timeout: 5))
        XCTAssertNotEqual(family.label, firstFamily)
        XCTAssertEqual(app.buttons.matching(identifier: "open-family").count, 1)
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
        let store = try startTestStore()
        defer { store.clearTransactions() }
        launch(day: 0, resetsStore: true)
        finishLevelCheck()
        tap("Close")
        tap("Explore")
        tap("locked-family")
        waitForPlans()
        takeScreenshot("Premium offer", delay: 1)
        subscribeButton.tap()

        XCTAssertTrue(app.buttons["open-family"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["locked-family"].waitForNonExistence(timeout: 20))
        takeScreenshot("Explore after buying")
    }

    func testDarkModeOnTheNewScreens() throws {
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        _ = try startTestStore()
        launch(day: 0, resetsStore: true, isPremium: false)
        finishLevelCheck()
        tap("Close")
        tap("Explore")
        takeScreenshot("Dark, Explore", delay: 0.5)
        tap("locked-family")
        waitForPlans()
        takeScreenshot("Dark, Premium offer", delay: 1)
    }

    func testLargestTextSizeOnTheNewScreens() throws {
        _ = try startTestStore()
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
        tap("Get Premium")
        waitForPlans()
        XCTAssertTrue(subscribeButton.isHittable)
        takeScreenshot("Largest text, Premium offer", delay: 1)
    }

    private var subscribeButton: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Subscribe'")).firstMatch
    }

    private func waitForPlans() {
        let yearly = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Yearly'")).firstMatch
        XCTAssertTrue(yearly.waitForExistence(timeout: 20), "The plans didn't load")
    }

    private func startTestStore() throws -> SKTestSession {
        let store = try SKTestSession(contentsOf: Self.storeURL)
        store.resetToDefaultState()
        store.clearTransactions()
        store.disableDialogs = true
        return store
    }

    private static let storeURL = URL(filePath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Config/Premium.storekit")
}
