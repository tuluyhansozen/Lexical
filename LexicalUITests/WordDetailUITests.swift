import XCTest

final class WordDetailUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testMissingMetadataIsTruthfulAndSpeechActionsAreSeparate() {
        let app = launchExploreFixture()
        // "spectrolexis" exists in no seed bundle: nothing can hydrate its metadata.
        app.buttons["explore.node.leaf.3"].tap()
        XCTAssertTrue(app.staticTexts["wordinfo.title"].waitForExistence(timeout: 10))

        let partOfSpeech = app.staticTexts["wordinfo.partOfSpeech"]
        XCTAssertTrue(partOfSpeech.waitForExistence(timeout: 5))
        XCTAssertEqual(partOfSpeech.label, "Part of speech unavailable")

        let pronounce = app.buttons["wordinfo.pronounceButton"]
        XCTAssertTrue(pronounce.exists)
        XCTAssertTrue(pronounce.isEnabled)
        XCTAssertEqual(pronounce.label, "Pronounce word")

        let readExample = app.buttons["wordinfo.readExampleButton"]
        XCTAssertTrue(readExample.exists, "the example action is present but disabled without a sentence")
        XCTAssertFalse(readExample.isEnabled)
    }

    func testSpeechControlsStayReachableAtAccessibilitySizes() {
        let app = launchExploreFixture(extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"
        ])
        app.buttons["explore.node.leaf.0"].tap()
        XCTAssertTrue(app.staticTexts["wordinfo.title"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["wordinfo.pronounceButton"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["wordinfo.pronounceButton"].isHittable)
        XCTAssertTrue(app.buttons["wordinfo.readExampleButton"].exists)
    }

    private func launchExploreFixture(extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "--lexical-ui-tests", "--lexical-e2e-reset-state", "--lexical-e2e-complete-onboarding",
            "--lexical-e2e-explore-fixture", "--lexical-debug-open-explore"
        ] + extraArguments
        app.launch()
        XCTAssertTrue(app.buttons["explore.node.leaf.0"].waitForExistence(timeout: 15))
        return app
    }
}
