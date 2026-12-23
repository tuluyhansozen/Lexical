import XCTest

/// Runs on any simulator. On iPhone the window is narrower than every limit,
/// so the bounds hold trivially; on iPad they check that content is centred
/// at a readable width instead of stretching edge to edge.
final class AdaptiveLayoutUITests: XCTestCase {
    private let readableWidth: CGFloat = 680
    private let tabItemsWidth: CGFloat = 600
    private let contentWidth: CGFloat = 1000

    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    func testStatsAndTabsStayCentredAtBoundedWidthsInBothOrientations() {
        let app = launch(["--lexical-e2e-scenario-regular-2words-day28-articles4", "--lexical-debug-open-stats"])
        XCTAssertTrue(app.buttons["stats.period.week"].waitForExistence(timeout: 15))
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            XCTAssertTrue(app.buttons["stats.period.week"].waitForExistence(timeout: 5))
            assertCentred(app.buttons["stats.period.week"].frame.minX, app.buttons["stats.period.year"].frame.maxX,
                          maxWidth: readableWidth, in: app, "stats periods (\(orientation.rawValue))")
            assertCentred(app.buttons["tab.learn"].frame.minX, app.buttons["tab.profile"].frame.maxX,
                          maxWidth: tabItemsWidth, in: app, "tab items (\(orientation.rawValue))")
            keepScreenshot("stats-\(orientation == .portrait ? "portrait" : "landscape")")
        }
    }

    func testReadingCardsFormColumnsOnWideWindows() {
        let app = launch(["--lexical-e2e-scenario-regular-2words-day28-articles4"])
        let matches = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'reading.article.'"))
        XCTAssertTrue(matches.firstMatch.waitForExistence(timeout: 15))
        keepScreenshot("reading-portrait")
        // One frame per card: the largest element carrying each card's identifier.
        var cards: [String: CGRect] = [:]
        for element in matches.allElementsBoundByIndex where element.frame.width * element.frame.height
            > (cards[element.identifier].map { $0.width * $0.height } ?? 0) {
            cards[element.identifier] = element.frame
        }
        for frame in cards.values {
            XCTAssertLessThanOrEqual(frame.width, contentWidth, "a card never spans a wide window")
        }
        let window = app.windows.firstMatch.frame
        if window.width >= 2 * 280 + 16 + 32, cards.count >= 3 {
            let rows = Dictionary(grouping: cards.values) { Int($0.minY.rounded()) }
            XCTAssertTrue(rows.values.contains { $0.count >= 2 }, "wide windows lay cards out in columns")
        }
    }

    func testRotationKeepsTheRevealedCardAndTheSelectedTab() {
        let app = launch(["--lexical-e2e-pending-prompt"])
        let reveal = app.buttons["prompt.revealButton"]
        XCTAssertTrue(reveal.waitForExistence(timeout: 15))
        reveal.tap()
        XCTAssertTrue(app.buttons["prompt.gradeGood"].waitForExistence(timeout: 5))
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["prompt.gradeGood"].waitForExistence(timeout: 5), "rotation keeps the revealed answer")
        keepScreenshot("prompt-revealed-landscape")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(app.buttons["prompt.gradeGood"].waitForExistence(timeout: 5))
        assertCentred(app.buttons["prompt.gradeAgain"].frame.minX, app.buttons["prompt.gradeEasy"].frame.maxX,
                      maxWidth: readableWidth, in: app, "grade buttons")

        app.buttons["prompt.closeButton"].tap()
        let stats = app.buttons["tab.stats"]
        XCTAssertTrue(stats.waitForExistence(timeout: 10))
        stats.tap()
        XCTAssertTrue(app.staticTexts["stats.title"].waitForExistence(timeout: 10))
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.staticTexts["stats.title"].waitForExistence(timeout: 5), "rotation keeps the selected tab")
        XCTAssertEqual(stats.value as? String, "Selected")
    }

    /// Evidence for the release ledger; kept in the result bundle.
    private func keepScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func assertCentred(_ minX: CGFloat, _ maxX: CGFloat, maxWidth: CGFloat, in app: XCUIApplication,
                               _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        let window = app.windows.firstMatch.frame
        XCTAssertLessThanOrEqual(maxX - minX, maxWidth + 1, "\(label) width", file: file, line: line)
        XCTAssertEqual((minX + maxX) / 2, window.midX, accuracy: 24, "\(label) centred", file: file, line: line)
        XCTAssertGreaterThanOrEqual(minX, window.minX, "\(label) inside the window", file: file, line: line)
        XCTAssertLessThanOrEqual(maxX, window.maxX, "\(label) inside the window", file: file, line: line)
    }

    private func launch(_ arguments: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--lexical-ui-tests", "--lexical-e2e-reset-state", "--lexical-e2e-complete-onboarding"] + arguments
        app.launch()
        return app
    }
}
